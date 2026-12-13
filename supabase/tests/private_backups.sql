-- Run as project administrator in the SQL editor after the storage migration.
-- Only temporary rows are used. Never writes to storage.objects or auth.users.
-- Compare normalized expressions and roles before simulating two user identities.
begin;
create temporary table masroofi_policy_test (bucket_id text, owner_id text, name text) on commit drop;
alter table pg_temp.masroofi_policy_test enable row level security;
grant select, insert, delete, update on pg_temp.masroofi_policy_test to authenticated, anon;
create policy masroofi_read_backup on pg_temp.masroofi_policy_test for select to authenticated
using (bucket_id = 'masroofi-backups' and owner_id = (select auth.uid())::text
       and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy masroofi_add_backup on pg_temp.masroofi_policy_test for insert to authenticated
with check (bucket_id = 'masroofi-backups' and owner_id = (select auth.uid())::text
            and (storage.foldername(name))[1] = (select auth.uid())::text
            and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}[.]mbak$'
            and coalesce((auth.jwt()->>'is_anonymous')::boolean,false) = false);

create policy masroofi_remove_backup on pg_temp.masroofi_policy_test for delete to authenticated
using (bucket_id = 'masroofi-backups' and owner_id = (select auth.uid())::text
       and (storage.foldername(name))[1] = (select auth.uid())::text);

do $test$
begin
 if (select count(*) from pg_policies s join pg_policies t
   on t.policyname = s.policyname and t.roles=s.roles and t.cmd=s.cmd and t.permissive=s.permissive
   and t.qual is not distinct from s.qual and t.with_check is not distinct from s.with_check
   where s.schemaname='storage' and s.tablename='objects'
     and t.schemaname=(select nspname from pg_namespace where oid=pg_my_temp_schema()) and t.tablename='masroofi_policy_test') <> 3
 then raise exception 'Policy expressions differ'; end if;
end
$test$;
set local role authenticated;
do $test$
declare
  a text := 'd0cbad40-e924-42de-8329-8e042ffd6c5b';
  b text := '3488a8c5-b6c1-4211-90e8-14d7f814cb4a';
  filename text := '/37557d53-55c2-4047-a53a-5f3a9b04b9fe.mbak';
  bucket text := 'masroofi-backups';
begin
  perform set_config('request.jwt.claims',json_build_object('sub',a,'role','authenticated','is_anonymous',false)::text,true);
  insert into pg_temp.masroofi_policy_test values(bucket,a,a||filename);
  if (select count(*) from pg_temp.masroofi_policy_test) <> 1 then raise exception 'Owner read failed'; end if;
  update pg_temp.masroofi_policy_test set name=a||filename;
  if found then raise exception 'Unexpected overwrite'; end if;
  perform set_config('request.jwt.claims',json_build_object('sub',b,'role','authenticated','is_anonymous',false)::text,true);
  if exists(select from pg_temp.masroofi_policy_test) then raise exception 'Unexpected read'; end if;
  delete from pg_temp.masroofi_policy_test where owner_id=a;
  if found then raise exception 'Unexpected delete'; end if;
  begin
    insert into pg_temp.masroofi_policy_test values(bucket,b,a||filename);
    raise exception 'Unexpected cross-folder write';
  exception when insufficient_privilege then null; end;
  begin
    insert into pg_temp.masroofi_policy_test values(bucket,a,b||filename);
    raise exception 'Unexpected owner mismatch';
  exception when insufficient_privilege then null; end;
  begin
    insert into pg_temp.masroofi_policy_test values(bucket,b,b||'/file.json');
    raise exception 'Unexpected wrong extension';
  exception when insufficient_privilege then null; end;
  insert into pg_temp.masroofi_policy_test values(bucket,b,b||filename);
  delete from pg_temp.masroofi_policy_test where owner_id=b;
  if not found then raise exception 'Owner delete failed'; end if;
  perform set_config('request.jwt.claims',json_build_object('sub',b,'role','authenticated','is_anonymous',true)::text,true);
  begin
    insert into pg_temp.masroofi_policy_test values(bucket,b,b||filename);
    raise exception 'Unexpected anonymous write';
  exception when insufficient_privilege then null; end;
end
$test$;
set local role anon;
do $test$
begin
  if exists(select from pg_temp.masroofi_policy_test) then raise exception 'Unexpected guest access'; end if;
end
$test$;
reset role;
select count(*)=1 as original_row_intact, true as rls_checks_passed from pg_temp.masroofi_policy_test;
rollback;
