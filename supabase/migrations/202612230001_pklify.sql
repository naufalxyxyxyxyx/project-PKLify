create schema pklify;
revoke all on schema pklify from public, anon, authenticated;
create table pklify.accounts (
 id integer generated always as identity primary key,
 uid uuid not null unique references auth.users(id) on delete restrict,
 identity text not null unique, nama text not null,
 role text not null check (role in ('admin','guru','siswa')),
 last_read bigint not null default 0
);
create table pklify.students (
 id integer primary key references pklify.accounts(id),
 teacher integer references pklify.accounts(id), placement jsonb, grade jsonb
);
create index on pklify.students(teacher);
create table pklify.records (
 id integer generated always as identity primary key,
 student integer not null references pklify.students(id),
 category text not null check (category in ('activities','locations')),
 body jsonb not null, object_path text unique
);
create index on pklify.records(student,category,id desc);
create table pklify.events (
 id integer generated always as identity primary key,
 student integer references pklify.students(id),
 actor integer not null references pklify.accounts(id),
 action text not null, detail text not null, created_at timestamptz not null default now()
);
create index on pklify.events(student,id desc);
alter table pklify.accounts enable row level security;
alter table pklify.students enable row level security;
alter table pklify.records enable row level security;
alter table pklify.events enable row level security;
revoke all on all tables in schema pklify from public,anon,authenticated;
insert into storage.buckets(id,name,public,file_size_limit)
values ('pklify-private','pklify-private',false,5242880);

-- Bootstrap from SQL editor with a confirmed Auth UUID and chosen username.
create function pklify.create_first_admin(auth_id uuid, username text, full_name text)
returns void language plpgsql security invoker set search_path = '' as $$
begin
 lock table pklify.accounts in exclusive mode;
 if exists(select 1 from pklify.accounts where role='admin') or
 not exists(select 1 from auth.users where id=auth_id and email_confirmed_at is not null)
 or btrim(username)='' or btrim(full_name)='' then
   raise exception 'Admin already exists or account is invalid';
 end if;
 insert into pklify.accounts(uid,identity,nama,role)
 values(auth_id,btrim(username),btrim(full_name),'admin');
end;
$$;
revoke all on function pklify.create_first_admin(uuid,text,text) from public,anon,authenticated;
