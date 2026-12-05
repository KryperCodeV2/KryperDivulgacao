-- Kryper Live Studio: initial schema for the first usable campaign flow.
-- Apply with Supabase SQL Editor or Supabase CLI. Never expose service_role in the client.
create extension if not exists pgcrypto;

create table if not exists public.campaigns (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (length(trim(title)) between 1 and 140),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  description text,
  starts_at timestamptz not null,
  duration_minutes integer check (duration_minutes is null or duration_minutes between 1 and 1440),
  status text not null default 'draft' check (status in ('draft','scheduled','live','ended','cancelled')),
  platforms text[] not null default '{}',
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists campaigns_owner_starts_idx on public.campaigns(owner_id, starts_at);

create table if not exists public.campaign_destinations (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid not null references public.campaigns(id) on delete cascade,
  platform text not null check (length(trim(platform)) between 1 and 40),
  url text not null check (url ~ '^https?://'),
  created_at timestamptz not null default now(),
  unique(campaign_id, platform, url)
);
create index if not exists destinations_campaign_idx on public.campaign_destinations(campaign_id);

create table if not exists public.communities (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (length(trim(name)) between 1 and 140),
  platform text not null check (platform in ('Telegram','WhatsApp','Facebook','Outra')),
  public_url text not null check (public_url ~ '^https?://'),
  normalized_url text not null,
  language text not null default 'pt-BR',
  topics text[] not null default '{}',
  source_url text,
  last_checked_at timestamptz,
  rules text,
  public_admin_contact text,
  notes text,
  status text not null default 'a_verificar' check (status in ('a_verificar','contato_iniciado','autorizada','recusada','link_indisponivel')),
  created_at timestamptz not null default now(),
  unique(owner_id, normalized_url)
);
create index if not exists communities_owner_status_idx on public.communities(owner_id, status);

create table if not exists public.community_authorizations (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.communities(id) on delete cascade,
  granted_by text not null,
  granted_at timestamptz not null,
  conditions text,
  created_at timestamptz not null default now()
);
create index if not exists community_authorizations_community_idx on public.community_authorizations(community_id, granted_at desc);

create table if not exists public.promo_links (
  id uuid primary key default gen_random_uuid(),
  code text not null unique default encode(gen_random_bytes(12),'hex'),
  campaign_id uuid not null references public.campaigns(id) on delete cascade,
  community_id uuid not null references public.communities(id) on delete cascade,
  published_at timestamptz,
  published_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique(campaign_id, community_id)
);
create index if not exists promo_links_campaign_idx on public.promo_links(campaign_id);

create table if not exists public.campaign_events (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid references public.campaigns(id) on delete set null,
  promo_link_id uuid references public.promo_links(id) on delete set null,
  event_type text not null check (event_type in ('invite_click','page_view','watch_click','subscriber_signup')),
  source_label text,
  created_at timestamptz not null default now()
);
create index if not exists campaign_events_campaign_created_idx on public.campaign_events(campaign_id, created_at desc);
create index if not exists campaign_events_type_created_idx on public.campaign_events(event_type, created_at desc);

alter table public.campaigns enable row level security;
alter table public.campaign_destinations enable row level security;
alter table public.communities enable row level security;
alter table public.community_authorizations enable row level security;
alter table public.promo_links enable row level security;
alter table public.campaign_events enable row level security;

drop policy if exists "owners manage campaigns" on public.campaigns;
create policy "owners manage campaigns" on public.campaigns for all to authenticated
using (owner_id = auth.uid()) with check (owner_id = auth.uid());

drop policy if exists "owners manage destinations" on public.campaign_destinations;
create policy "owners manage destinations" on public.campaign_destinations for all to authenticated
using (exists(select 1 from public.campaigns c where c.id=campaign_id and c.owner_id=auth.uid()))
with check (exists(select 1 from public.campaigns c where c.id=campaign_id and c.owner_id=auth.uid()));

drop policy if exists "owners manage communities" on public.communities;
create policy "owners manage communities" on public.communities for all to authenticated
using (owner_id = auth.uid()) with check (owner_id = auth.uid());

drop policy if exists "owners manage authorizations" on public.community_authorizations;
create policy "owners manage authorizations" on public.community_authorizations for all to authenticated
using (exists(select 1 from public.communities c where c.id=community_id and c.owner_id=auth.uid()))
with check (exists(select 1 from public.communities c where c.id=community_id and c.owner_id=auth.uid()));

drop policy if exists "owners manage promo links" on public.promo_links;
create policy "owners manage promo links" on public.promo_links for all to authenticated
using (
  exists(select 1 from public.campaigns c where c.id=campaign_id and c.owner_id=auth.uid())
  and exists(select 1 from public.communities g where g.id=community_id and g.owner_id=auth.uid())
) with check (
  exists(select 1 from public.campaigns c where c.id=campaign_id and c.owner_id=auth.uid())
  and exists(select 1 from public.communities g where g.id=community_id and g.owner_id=auth.uid())
);

drop policy if exists "owners read campaign events" on public.campaign_events;
create policy "owners read campaign events" on public.campaign_events for select to authenticated
using (exists(select 1 from public.campaigns c where c.id=campaign_id and c.owner_id=auth.uid()));

-- Public visitors receive only published campaign fields and destinations through this function.
create or replace function public.get_public_campaign(p_slug text)
returns jsonb language sql stable security definer set search_path = public
as $$
  select jsonb_build_object(
    'id', c.id, 'title', c.title, 'slug', c.slug, 'description', c.description,
    'starts_at', c.starts_at, 'status', c.status,
    'platforms', c.platforms,
    'destinations', coalesce((
      select jsonb_agg(jsonb_build_object('platform',d.platform,'url',d.url) order by d.created_at)
      from public.campaign_destinations d where d.campaign_id=c.id
    ), '[]'::jsonb)
  )
  from public.campaigns c
  where c.slug=p_slug and c.published_at is not null and c.status in ('scheduled','live','ended')
  limit 1;
$$;
revoke all on function public.get_public_campaign(text) from public;
grant execute on function public.get_public_campaign(text) to anon, authenticated;

-- A code is generated by the server. It resolves only to the campaign linked to that code.
create or replace function public.resolve_tracked_link(p_code text)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare v_slug text; v_campaign uuid; v_name text;
begin
  select c.slug,c.id,g.name into v_slug,v_campaign,v_name
  from public.promo_links p
  join public.campaigns c on c.id=p.campaign_id
  join public.communities g on g.id=p.community_id
  where p.code=p_code and c.published_at is not null and c.status in ('scheduled','live','ended')
  limit 1;
  if v_slug is null then return null; end if;
  insert into public.campaign_events(campaign_id,promo_link_id,event_type,source_label)
  select v_campaign,p.id,'invite_click',v_name from public.promo_links p where p.code=p_code;
  return jsonb_build_object('slug',v_slug);
end;
$$;
revoke all on function public.resolve_tracked_link(text) from public;
grant execute on function public.resolve_tracked_link(text) to anon, authenticated;

create or replace function public.record_public_event(p_slug text, p_event_type text, p_code text default null)
returns boolean language plpgsql security definer set search_path = public
as $$
declare v_campaign uuid; v_link uuid; v_source text;
begin
  if p_event_type not in ('page_view','watch_click') then return false; end if;
  select id into v_campaign from public.campaigns
  where slug=p_slug and published_at is not null and status in ('scheduled','live','ended') limit 1;
  if v_campaign is null then return false; end if;
  if p_code is not null then
    select p.id,g.name into v_link,v_source from public.promo_links p join public.communities g on g.id=p.community_id
    where p.code=p_code and p.campaign_id=v_campaign limit 1;
  end if;
  insert into public.campaign_events(campaign_id,promo_link_id,event_type,source_label)
  values(v_campaign,v_link,p_event_type,v_source);
  return true;
end;
$$;
revoke all on function public.record_public_event(text,text,text) from public;
grant execute on function public.record_public_event(text,text,text) to anon, authenticated;
