-- ============================================
-- CA1: REVIEW STORED PROCEDURES / FUNCTIONS
-- Run AFTER CreateReviewCommentTables.sql
--
-- All validation and access control happen here, not in the app.
-- Errors are raised with RAISE EXCEPTION so the message reaches the
-- application (err.message) and pgAdmin unchanged.
-- ============================================

-- --------------------------------------------
-- create_review
-- Rules:
--   * member and product must exist
--   * rating 1-5, review text 1-1000 characters
--   * member must have a COMPLETED order containing the product
--   * one review per member per product
-- --------------------------------------------
CREATE OR REPLACE PROCEDURE public.create_review(
    p_member_id   INTEGER,
    p_product_id  INTEGER,
    p_rating      INTEGER,
    p_review_text TEXT,
    INOUT p_review_id INTEGER DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_member_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;

    IF p_product_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.product WHERE id = p_product_id) THEN
        RAISE EXCEPTION 'Product does not exist.';
    END IF;

    IF p_rating IS NULL OR p_rating NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Rating must be a whole number from 1 to 5.';
    END IF;

    IF p_review_text IS NULL OR btrim(p_review_text) = '' THEN
        RAISE EXCEPTION 'Review text cannot be empty.';
    END IF;

    IF length(btrim(p_review_text)) > 1000 THEN
        RAISE EXCEPTION 'Review text cannot exceed 1000 characters.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM public.sale_order so
        JOIN public.sale_order_item soi ON soi.sale_order_id = so.id
        WHERE so.member_id = p_member_id
          AND soi.product_id = p_product_id
          AND so.status = 'COMPLETED'
    ) THEN
        RAISE EXCEPTION 'You can only review products from your completed orders.';
    END IF;

    IF EXISTS (SELECT 1 FROM public.review WHERE member_id = p_member_id AND product_id = p_product_id) THEN
        RAISE EXCEPTION 'You have already reviewed this product. Update your existing review instead.';
    END IF;

    INSERT INTO public.review (member_id, product_id, rating, review_text)
    VALUES (p_member_id, p_product_id, p_rating, btrim(p_review_text))
    RETURNING id INTO p_review_id;
END;
$$;

-- --------------------------------------------
-- update_review
-- Rules:
--   * review must exist
--   * only the review's author can update it
--   * same rating / text rules as create_review
-- --------------------------------------------
CREATE OR REPLACE PROCEDURE public.update_review(
    p_review_id   INTEGER,
    p_member_id   INTEGER,
    p_rating      INTEGER,
    p_review_text TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_owner_id INTEGER;
BEGIN
    SELECT member_id INTO v_owner_id FROM public.review WHERE id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review does not exist.';
    END IF;

    IF v_owner_id IS DISTINCT FROM p_member_id THEN
        RAISE EXCEPTION 'You can only update your own reviews.';
    END IF;

    IF p_rating IS NULL OR p_rating NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Rating must be a whole number from 1 to 5.';
    END IF;

    IF p_review_text IS NULL OR btrim(p_review_text) = '' THEN
        RAISE EXCEPTION 'Review text cannot be empty.';
    END IF;

    IF length(btrim(p_review_text)) > 1000 THEN
        RAISE EXCEPTION 'Review text cannot exceed 1000 characters.';
    END IF;

    UPDATE public.review
    SET rating      = p_rating,
        review_text = btrim(p_review_text),
        updated_at  = CURRENT_TIMESTAMP
    WHERE id = p_review_id;
END;
$$;

-- --------------------------------------------
-- delete_review
-- Rules:
--   * review must exist
--   * only the review's author can delete it
--   * all comments (and nested replies) on the review are deleted too
-- --------------------------------------------
CREATE OR REPLACE PROCEDURE public.delete_review(
    p_review_id INTEGER,
    p_member_id INTEGER
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_owner_id INTEGER;
BEGIN
    SELECT member_id INTO v_owner_id FROM public.review WHERE id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review does not exist.';
    END IF;

    IF v_owner_id IS DISTINCT FROM p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own reviews.';
    END IF;

    -- Explicit for clarity; fk_comment_review ON DELETE CASCADE would also do this.
    DELETE FROM public.comment WHERE review_id = p_review_id;
    DELETE FROM public.review  WHERE id = p_review_id;
END;
$$;

-- --------------------------------------------
-- get_reviews
-- Returns all reviews written by a member, newest update first,
-- with product name and comment count for display.
-- --------------------------------------------
CREATE OR REPLACE FUNCTION public.get_reviews(p_member_id INTEGER)
RETURNS TABLE (
    review_id     INTEGER,
    product_id    INTEGER,
    product_name  VARCHAR,
    rating        SMALLINT,
    review_text   TEXT,
    created_at    TIMESTAMP,
    updated_at    TIMESTAMP,
    comment_count BIGINT
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_member_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;

    RETURN QUERY
    SELECT r.id,
           r.product_id,
           p.name,
           r.rating,
           r.review_text,
           r.created_at,
           r.updated_at,
           (SELECT COUNT(*) FROM public.comment c
             WHERE c.review_id = r.id AND NOT c.is_deleted)
    FROM public.review r
    JOIN public.product p ON p.id = r.product_id
    WHERE r.member_id = p_member_id
    ORDER BY r.updated_at DESC;
END;
$$;
