# UniSignal v2 (staging, not yet connected)
This is a proposed replacement for the public demo. Do not replace the live
index.html until integration and moderation tests pass.

1. Create a Supabase project in a suitable region. Run schema.sql once in its SQL editor.
2. Set Auth email confirmation ON. Configure a custom SMTP provider able to
   deliver to academic addresses. Set both confirmation and magic-link email
   templates to contain {{ .Token }} (numeric code); set Site URL to the
   GitHub Pages URL. Configure appropriate email and signup rate limits.
3. Put the project URL and *public publishable/anon* key in config.js;
   never use a service-role key. Upload index.html and config.js together.
4. Sign in with the owner's account; add its auth user ID to unisignal.admins
   using SQL editor. Never expose an admin role in front-end code.
5. Test with separate verified academic addresses; confirm pending reviews
   cannot be read publicly, anonymous users cannot submit or moderate,
   nonacademic users cannot submit, approved reviews appear in another
   browser, reports can be resolved, and authors can withdraw their reviews.
6. Before broad release, complete privacy notice, abuse and non-student takedown
   channel, retention/deletion, accessibility and security review.

Academic email verification shows mailbox control, not student enrolment or
affiliation with a specific university. Moderation is manual, not truth verification.
No marks are collected or displayed. Users' email and UUID never appear in the
public RPC. The staged public HTML has no fictional ratings.

Official references:
https://supabase.com/docs/guides/auth/auth-smtp
https://supabase.com/docs/guides/auth/auth-email-templates
