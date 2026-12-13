begin;
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('masroofi-backups', 'masroofi-backups', false, 50000000, array['application/octet-stream']);

create policy masroofi_read_backup on storage.objects for select to authenticated
using (bucket_id = 'masroofi-backups' and owner_id = (select auth.uid())::text
       and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy masroofi_add_backup on storage.objects for insert to authenticated
with check (bucket_id = 'masroofi-backups' and owner_id = (select auth.uid())::text
            and (storage.foldername(name))[1] = (select auth.uid())::text
            and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}[.]mbak$'
            and coalesce((auth.jwt()->>'is_anonymous')::boolean,false) = false);

create policy masroofi_remove_backup on storage.objects for delete to authenticated
using (bucket_id = 'masroofi-backups' and owner_id = (select auth.uid())::text
       and (storage.foldername(name))[1] = (select auth.uid())::text);
commit;
