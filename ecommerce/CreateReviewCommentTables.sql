-- ============================================
-- CA1: REVIEW & COMMENT TABLES
-- Run AFTER CreateDbTable.sql and SeedData.sql
-- ============================================

DROP TABLE IF EXISTS public.comment CASCADE;
DROP TABLE IF EXISTS public.review CASCADE;

-- --------------------------------------------
-- review
-- One review per member per product.
-- A member may order the same product many times, but only
-- reviews it once; they edit that review to change their opinion.
-- --------------------------------------------
CREATE TABLE public.review (
    id          SERIAL PRIMARY KEY,
    member_id   INTEGER  NOT NULL,
    product_id  INTEGER  NOT NULL,
    rating      SMALLINT NOT NULL,
    review_text TEXT     NOT NULL,
    created_at  TIMESTAMP WITHOUT TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at  TIMESTAMP WITHOUT TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_review_member  FOREIGN KEY (member_id)  REFERENCES public.member(id)  ON DELETE CASCADE,
    CONSTRAINT fk_review_product FOREIGN KEY (product_id) REFERENCES public.product(id) ON DELETE CASCADE,
    CONSTRAINT uq_review_member_product UNIQUE (member_id, product_id),
    CONSTRAINT chk_review_rating CHECK (rating BETWEEN 1 AND 5),
    CONSTRAINT chk_review_text   CHECK (length(btrim(review_text)) BETWEEN 1 AND 1000),
    CONSTRAINT chk_review_dates  CHECK (updated_at >= created_at)
);

CREATE INDEX idx_review_product ON public.review(product_id);

-- --------------------------------------------
-- comment
-- Self-referencing table for nested replies.
--   parent_comment_id IS NULL  -> top-level comment on the review
--   parent_comment_id NOT NULL -> reply to another comment
-- The composite FK (parent_comment_id, review_id) guarantees a reply
-- always belongs to the same review as the comment it replies to.
-- is_deleted supports "soft delete": a comment that still has replies
-- is blanked out instead of removed, so the thread stays intact.
-- --------------------------------------------
CREATE TABLE public.comment (
    id                SERIAL PRIMARY KEY,
    review_id         INTEGER NOT NULL,
    member_id         INTEGER NOT NULL,
    parent_comment_id INTEGER NULL,
    comment_text      TEXT    NOT NULL,
    is_deleted        BOOLEAN NOT NULL DEFAULT FALSE,
    created_at        TIMESTAMP WITHOUT TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT uq_comment_id_review UNIQUE (id, review_id),
    CONSTRAINT fk_comment_review FOREIGN KEY (review_id) REFERENCES public.review(id) ON DELETE CASCADE,
    CONSTRAINT fk_comment_member FOREIGN KEY (member_id) REFERENCES public.member(id) ON DELETE CASCADE,
    CONSTRAINT fk_comment_parent FOREIGN KEY (parent_comment_id, review_id)
        REFERENCES public.comment(id, review_id) ON DELETE CASCADE,
    CONSTRAINT chk_comment_not_self_parent CHECK (parent_comment_id IS NULL OR parent_comment_id <> id),
    CONSTRAINT chk_comment_text CHECK (length(btrim(comment_text)) BETWEEN 1 AND 500)
);

CREATE INDEX idx_comment_review ON public.comment(review_id);
CREATE INDEX idx_comment_parent ON public.comment(parent_comment_id);
