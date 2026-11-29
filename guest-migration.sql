-- Applied to the live project. Run once after schema.sql for new projects.
begin;
create or replace function unisignal.academic() returns boolean language sql stable security definer set search_path='' as $$ select auth.uid() is not null and exists(select 1 from auth.users where id=auth.uid()) $$;
comment on function unisignal.academic() is 'Legacy name: checks valid guest or account session, not academic verification.';
alter table unisignal.reviews add constraint unisignal_kcl_only check (profile->>'uni' = 'King''s College London' and profile->>'region' = 'England') not valid;
create or replace function public.us_public_reviews() returns jsonb language sql stable security definer set search_path='' as $$ select coalesce(jsonb_agg(jsonb_build_object('id',id,'profile_key',profile_key,'profile',profile,'review',review) order by created_at desc),'[]'::jsonb) from unisignal.reviews where status='approved' and profile->>'uni' = 'King''s College London' $$;
commit;
