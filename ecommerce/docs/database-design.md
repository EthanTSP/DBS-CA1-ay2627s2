# Database Design – Review & Comment

New tables are added in `CreateReviewCommentTables.sql`. The 5 original tables are unchanged.

## review
| Column | Type | Constraints |
|---|---|---|
| id | SERIAL | PK |
| member_id | INTEGER | NOT NULL, FK → member(id), ON DELETE CASCADE |
| product_id | INTEGER | NOT NULL, FK → product(id), ON DELETE CASCADE |
| rating | SMALLINT | NOT NULL, CHECK 1–5 |
| review_text | TEXT | NOT NULL, CHECK 1–1000 chars (trimmed) |
| created_at | TIMESTAMP | NOT NULL, DEFAULT now |
| updated_at | TIMESTAMP | NOT NULL, DEFAULT now, CHECK ≥ created_at |

UNIQUE (member_id, product_id)

## comment
| Column | Type | Constraints |
|---|---|---|
| id | SERIAL | PK |
| review_id | INTEGER | NOT NULL, FK → review(id), ON DELETE CASCADE |
| member_id | INTEGER | NOT NULL, FK → member(id), ON DELETE CASCADE |
| parent_comment_id | INTEGER | NULL; FK (parent_comment_id, review_id) → comment(id, review_id), ON DELETE CASCADE |
| comment_text | TEXT | NOT NULL, CHECK 1–500 chars (trimmed) |
| is_deleted | BOOLEAN | NOT NULL, DEFAULT FALSE |
| created_at | TIMESTAMP | NOT NULL, DEFAULT now |

UNIQUE (id, review_id); CHECK parent_comment_id ≠ id

## Relationships
- member 1 — 0..* review
- product 1 — 0..* review
- review 1 — 0..* comment
- member 1 — 0..* comment
- comment 1 — 0..* comment (replies, self-referencing)

## Assumptions and design decisions
1. **One review per member per product.** A member may buy the same product in several orders, but a second review would duplicate the first. They update their existing review instead. This is enforced by `uq_review_member_product`.
2. **Review is linked to product, not to a sale order item.** The rule "only for products from a COMPLETED order" is checked in `create_review` against sale_order and sale_order_item. This avoids tying a review to one specific order.
3. **Eligibility is checked only when a review is created.** If an order's status changes later, existing reviews remain.
4. **`updated_at` stores the "Last Updated" time shown on the page.** `created_at` is kept so edits can be told apart from new reviews.
5. **Replies use a self-referencing `parent_comment_id`.** A NULL value means a top-level comment. This supports replies nested to any depth with a single table.
6. **A reply must belong to the same review as its parent.** The composite FK `(parent_comment_id, review_id)` → `comment(id, review_id)` enforces this in the schema itself, not just in procedures.
7. **Comments are soft-deleted (`is_deleted`).** Deleting a comment that has replies blanks it out instead of removing it, so other members' replies are not lost.
8. **Deleting a review deletes all its comments.** The procedure does this explicitly, and the FK cascade does it as well.
9. **Validation lives in the database.** All business rules (ownership, completed order, rating range, text length) are checked in the stored procedures. The table CHECK constraints act as a final safety net.
