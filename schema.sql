-- UniSignal v2. Run once in a fresh Supabase project. No secrets.
begin;
create schema if not exists unisignal;
revoke all on schema unisignal from public, anon, authenticated;
create table unisignal.reviews (
 id uuid primary key default gen_random_uuid(),
 author uuid not null references auth.users(id) on delete cascade,
 profile_key text not null,
 profile jsonb not null,
 review jsonb not null,
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 created_at timestamptz not null default now(),
 moderated_at timestamptz,
 unique(author,profile_key)
);
create table unisignal.admins(user_id uuid primary key references auth.users(id) on delete cascade);
create table unisignal.reports(
 id uuid primary key default gen_random_uuid(), review_id uuid not null references unisignal.reviews(id) on delete cascade,
 reporter uuid not null references auth.users(id) on delete cascade,
 reason text not null check(length(reason) between 10 and 500),
 created_at timestamptz not null default now(), resolved boolean not null default false,
 unique(review_id,reporter)
);
alter table unisignal.reviews enable row level security;
alter table unisignal.admins enable row level security;
alter table unisignal.reports enable row level security;
revoke all on all tables in schema unisignal from public,anon,authenticated;
create function unisignal.academic() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from auth.users where id=auth.uid() and email_confirmed_at is not null and lower(email) ~ '^[^@[:space:]]+@([a-z0-9-]+\.)+ac\.uk$')
$$;
create function unisignal.admin() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from unisignal.admins where user_id=auth.uid())
$$;
create function public.us_is_admin() returns boolean language sql stable security definer set search_path='' as $$ select unisignal.admin() $$;
create function public.us_submit(p jsonb,r jsonb) returns uuid language plpgsql security definer set search_path='' as $$
declare k text; result uuid; clean_p jsonb; clean_r jsonb; d text;
begin
 if not unisignal.academic() then raise exception 'Verify a UK academic email first'; end if;
 if jsonb_typeof(p) is distinct from 'object' or jsonb_typeof(r) is distinct from 'object' then raise exception 'Invalid submission'; end if;
 if coalesce(p->>'type','') not in ('lecturer','module') or coalesce(p->>'region','') not in ('England','Scotland','Wales','Northern Ireland') then raise exception 'Invalid profile'; end if;
 foreach d in array array['name','uni','dept'] loop
  if length(btrim(coalesce(p->>d,''))) not between 2 and 100 then raise exception 'Invalid profile field'; end if;
 end loop;
 if length(btrim(coalesce(r->>'comment',''))) not between 20 and 1500 or coalesce(r->>'year','') not in ('2026/27','2025/26','2024/25','2023/24','Earlier') or coalesce(r->>'recommend','') not in ('Yes','Maybe','No') or r->'firsthand' is distinct from 'true'::jsonb then raise exception 'Invalid review'; end if;
 if r->>'comment' ~* '[[:alnum:]._%+-]+@[[:alnum:].-]+\.[a-z]{2,}' then raise exception 'Do not include email addresses'; end if;
 foreach d in array array['quality','strict','fair','feedback','clarity','workload'] loop
  if coalesce(r->>d,'') !~ '^[1-5]$' then raise exception 'Invalid rating'; end if;
 end loop;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text,0));
 if (select count(*) from unisignal.reviews where author=auth.uid() and created_at>now()-interval '24 hours')>=5 then raise exception 'Daily review limit reached'; end if;
 clean_p:=jsonb_build_object('type',p->>'type','name',btrim(p->>'name'),'uni',btrim(p->>'uni'),'dept',btrim(p->>'dept'),'region',p->>'region');
 clean_r:=jsonb_build_object('comment',btrim(r->>'comment'),'year',r->>'year','recommend',r->>'recommend','quality',(r->>'quality')::int,'strict',(r->>'strict')::int,'fair',(r->>'fair')::int,'feedback',(r->>'feedback')::int,'clarity',(r->>'clarity')::int,'workload',(r->>'workload')::int);
 k:=lower(regexp_replace(btrim(p->>'uni'),'\s+',' ','g'))||'|'||(p->>'type')||'|'||lower(regexp_replace(btrim(p->>'name'),'\s+',' ','g'));
 insert into unisignal.reviews(author,profile_key,profile,review) values(auth.uid(),k,clean_p,clean_r) returning id into result;
 return result;
exception when unique_violation then raise exception 'You already submitted a review for this profile';
end $$;
create function public.us_public_reviews() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'profile_key',profile_key,'profile',profile,'review',review) order by created_at desc),'[]'::jsonb)
 from unisignal.reviews where status='approved'
$$;
create function public.us_my_reviews() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'profile',profile,'review',review,'status',status) order by created_at desc),'[]'::jsonb)
 from unisignal.reviews where author=auth.uid()
$$;
create function public.us_withdraw(review_id uuid) returns void language sql security definer set search_path='' as $$
 delete from unisignal.reviews where id=us_withdraw.review_id and author=auth.uid()
$$;
create function public.us_report(review_id uuid,reason text) returns void language plpgsql security definer set search_path='' as $$
 begin
 if not unisignal.academic() then raise exception 'Academic email required'; end if;
 if not exists(select 1 from unisignal.reviews where id=us_report.review_id and status='approved') then raise exception 'Review unavailable'; end if;
 insert into unisignal.reports(review_id,reporter,reason) values(review_id,auth.uid(),btrim(reason));
 end $$;
create function public.us_queue() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not unisignal.admin() then raise exception 'Not authorised'; end if;
 return jsonb_build_object('pending',coalesce((select jsonb_agg(jsonb_build_object('id',id,'profile',profile,'review',review)) from unisignal.reviews where status='pending'),'[]'::jsonb),
 'reports',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'review_id',r.review_id,'reason',r.reason,'profile',v.profile,'review',v.review)) from unisignal.reports r join unisignal.reviews v on v.id=r.review_id where not r.resolved),'[]'::jsonb));
end $$;
create function public.us_moderate(review_id uuid,decision text) returns void language plpgsql security definer set search_path='' as $$
 begin
 if not unisignal.admin() then raise exception 'Not authorised'; end if;
 if decision not in ('approved','rejected') then raise exception 'Invalid decision'; end if;
 update unisignal.reviews set status=decision,moderated_at=now() where id=us_moderate.review_id;
 update unisignal.reports set resolved=true where reports.review_id=us_moderate.review_id;
 end $$;
revoke execute on all functions in schema unisignal from public,anon,authenticated;
revoke execute on function public.us_is_admin(),public.us_submit(jsonb,jsonb),public.us_public_reviews(),public.us_my_reviews(),public.us_withdraw(uuid),public.us_report(uuid,text),public.us_queue(),public.us_moderate(uuid,text) from public,anon,authenticated;
grant execute on function public.us_public_reviews() to anon,authenticated;
grant execute on function public.us_is_admin(),public.us_submit(jsonb,jsonb),public.us_my_reviews(),public.us_withdraw(uuid),public.us_report(uuid,text),public.us_queue(),public.us_moderate(uuid,text) to authenticated;
commit;
