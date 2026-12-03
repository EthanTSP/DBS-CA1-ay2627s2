-- ============================================
-- CA1: REVIEW PROCEDURE TESTS
-- Run in pgAdmin Query Tool one block at a time, or with psql.
-- Uses seed data: member 2 (johnsmith) has COMPLETED orders for products 1, 3, 5.
--                 member 4 (mikewong) only has a PACKING order for product 4.
--                 member 6 (davidtan) only has a CANCELLED order for product 9.
-- Each "expect error" test is wrapped so the script keeps running.
-- ============================================

-- Start from empty review/comment tables so IDs are predictable
TRUNCATE public.comment, public.review RESTART IDENTITY;

-- ---------- Valid cases ----------
CALL public.create_review(2, 1, 5, 'Awesome bottle, keeps water cold all day.');  -- review 1
CALL public.create_review(3, 2, 1, 'Poor, lid started leaking after a week.');     -- review 2
SELECT * FROM public.get_reviews(2);

-- ---------- Expected errors ----------
DO $$
DECLARE
    tests TEXT[] := ARRAY[
        'CALL public.create_review(999, 1, 5, ''x'')',                -- member does not exist
        'CALL public.create_review(2, 999, 5, ''x'')',                -- product does not exist
        'CALL public.create_review(2, 3, 6, ''x'')',                  -- rating out of range
        'CALL public.create_review(2, 3, 4, ''   '')',                -- empty text
        'CALL public.create_review(2, 2, 4, ''never ordered'')',      -- product not ordered
        'CALL public.create_review(4, 4, 4, ''still packing'')',      -- order not COMPLETED
        'CALL public.create_review(6, 9, 4, ''cancelled order'')',    -- order CANCELLED
        'CALL public.create_review(2, 1, 4, ''second review'')',      -- duplicate review
        'CALL public.update_review(999, 2, 4, ''x'')',                -- review does not exist
        'CALL public.update_review(2, 2, 4, ''not mine'')',            -- not owner (review 2 is janetaylor''s)
        'CALL public.delete_review(2, 2)',                             -- not owner
        'SELECT * FROM public.get_reviews(999)'                       -- member does not exist
    ];
    t TEXT;
BEGIN
    FOREACH t IN ARRAY tests LOOP
        BEGIN
            EXECUTE t;
            RAISE NOTICE 'UNEXPECTED SUCCESS: %', t;
        EXCEPTION WHEN OTHERS THEN
            RAISE NOTICE 'OK  -> %', SQLERRM;
        END;
    END LOOP;
END $$;

-- ---------- Update and delete own review ----------
CALL public.update_review(1, 2, 4, 'Still great, but the paint chipped a little.');
SELECT * FROM public.get_reviews(2);

-- Delete removes the review's comments too
INSERT INTO public.comment (review_id, member_id, comment_text)
VALUES (1, 3, 'Which colour did you get?');
CALL public.delete_review(1, 2);
SELECT COUNT(*) AS remaining_comments FROM public.comment;   -- expect 0
SELECT * FROM public.get_reviews(2);                          -- expect no rows
