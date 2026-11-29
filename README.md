# UniSignal KCL
Public beta for King's College London: https://milotundo07.github.io/unisignal-uk/

The directory contains real staff and modules, with links to official listings.
No fake reviews. Visitors create private guest sessions automatically when they
submit a review or report; no registration, email, or password is required.
Reviews are unverified and pending until a moderator approves them.

## Database setup
For a fresh Supabase project, run schema.sql then guest-migration.sql. Enable
anonymous sign-ins in Authentication > Sign In / Providers. Place only the
public project URL and publishable key in config.js. Never publish privileged
keys or passwords. Both migrations are already applied to the live project.

## Owner moderation
In the Supabase SQL editor, inspect submissions:
```sql
select id, profile, review, status, created_at
from unisignal.reviews where status = 'pending' order by created_at;
```
After checking a genuine review, approve it by ID:
```sql
update unisignal.reviews set status='approved', moderated_at=now()
where id = 'REPLACE_WITH_REVIEW_UUID' and status='pending';
```
For rejection, use status='rejected'. The app only exposes approved KCL reviews.
The moderator can also inspect unisignal.reports. An authenticated moderator UI
exists behind a private admin allowlist; no guest is granted admin by default.

## Before broad release
Anonymous submissions cannot confirm student status. One review per profile per
guest and five per day per guest are enforced; clearing browser data may create
a new guest. Add invisible CAPTCHA, review signup rate limits, provide a public
takedown/contact route, and complete privacy, retention and accessibility checks.
Guest review history is tied to the submitting browser session.
