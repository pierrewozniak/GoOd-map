-- Schéma Good Maps : à exécuter dans Supabase > SQL Editor.

create table if not exists public.activities (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  description text not null default '',
  address text not null default '',
  city text not null default '',
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  categories text[] not null default '{}',
  accessibility text[] not null default '{}',
  website text,
  created_at timestamptz not null default now()
);

create index if not exists activities_categories_idx
  on public.activities using gin (categories);
create index if not exists activities_accessibility_idx
  on public.activities using gin (accessibility);

-- Lecture publique, aucune écriture depuis l'application.
alter table public.activities enable row level security;

drop policy if exists "activities_read_all" on public.activities;
create policy "activities_read_all"
  on public.activities for select
  using (true);

-- Recherche par rayon (formule de haversine, sans PostGIS).
-- p_categories / p_accessibility vides = pas de filtre.
-- Une activité doit couvrir TOUS les besoins d'accessibilité demandés
-- et correspondre à AU MOINS un centre d'intérêt.
create or replace function public.search_activities(
  p_latitude double precision,
  p_longitude double precision,
  p_radius_km double precision,
  p_categories text[] default '{}',
  p_accessibility text[] default '{}'
)
returns table (
  id uuid,
  name text,
  description text,
  address text,
  city text,
  latitude double precision,
  longitude double precision,
  categories text[],
  accessibility text[],
  website text,
  distance_km double precision
)
language sql
stable
as $$
  select * from (
    select
      a.id, a.name, a.description, a.address, a.city,
      a.latitude, a.longitude, a.categories, a.accessibility, a.website,
      2 * 6371 * asin(sqrt(
        power(sin(radians(a.latitude - p_latitude) / 2), 2) +
        cos(radians(p_latitude)) * cos(radians(a.latitude)) *
        power(sin(radians(a.longitude - p_longitude) / 2), 2)
      )) as distance_km
    from public.activities a
    where (cardinality(p_categories) = 0 or a.categories && p_categories)
      and (cardinality(p_accessibility) = 0 or a.accessibility @> p_accessibility)
  ) r
  where r.distance_km <= p_radius_km
  order by r.distance_km;
$$;

grant execute on function public.search_activities(
  double precision, double precision, double precision, text[], text[]
) to anon, authenticated;

-- Données d'exemple (région lilloise).
insert into public.activities
  (name, description, address, city, latitude, longitude, categories, accessibility, website)
values
  ('Palais des Beaux-Arts de Lille',
   'L''un des plus grands musées de France, accessible de plain-pied.',
   'Place de la République', 'Lille', 50.63146, 3.06093,
   array['Musées','Culture','Patrimoine'],
   array['Mobilité réduite','Fauteuil roulant','Difficulté à marcher'], null),
  ('Citadelle de Lille et Bois de Boulogne',
   'Promenade le long des remparts et des allées du parc.',
   'Avenue du 43e Régiment d''Infanterie', 'Lille', 50.64074, 3.04590,
   array['Nature','Histoire','Promenade','Patrimoine'],
   array['Difficulté à marcher','Mobilité réduite'], null),
  ('Zoo de Lille',
   'Parc animalier gratuit au cœur de la ville, chemins larges.',
   '155 Avenue de la Marne', 'Lille', 50.64189, 3.04861,
   array['Animaux','Nature','Loisirs','Promenade'],
   array['Fauteuil roulant','Mobilité réduite','Difficulté à marcher'], null),
  ('LaM - Lille Métropole Musée d''art moderne',
   'Musée d''art moderne, d''art contemporain et d''art brut.',
   '1 Allée du Musée', 'Villeneuve-d''Ascq', 50.64983, 3.14570,
   array['Musées','Culture'],
   array['Fauteuil roulant','Mobilité réduite','Déficience visuelle','Déficience auditive'], null),
  ('Parc du Héron',
   'Grand parc naturel avec sentiers aménagés autour des étangs.',
   'Chemin du Halage', 'Villeneuve-d''Ascq', 50.62790, 3.15950,
   array['Nature','Promenade','Animaux'],
   array['Mobilité réduite','Difficulté à marcher'], null),
  ('Louvre-Lens',
   'Musée installé sur un ancien carreau de mine, entièrement accessible.',
   '99 Rue Paul Bert', 'Lens', 50.43210, 2.81800,
   array['Musées','Culture','Histoire'],
   array['Fauteuil roulant','Mobilité réduite','Déficience visuelle','Déficience auditive','Troubles cognitifs'], null),
  ('Beffroi d''Arras et Boves',
   'Beffroi classé à l''UNESCO et places baroques d''Arras.',
   'Place des Héros', 'Arras', 50.29120, 2.77720,
   array['Histoire','Patrimoine','Culture','Promenade'],
   array['Mobilité réduite'], null),
  ('Stade Pierre-Mauroy - visite',
   'Visite guidée du stade et de ses coulisses.',
   '261 Boulevard de Tournai', 'Villeneuve-d''Ascq', 50.61190, 3.13040,
   array['Sport','Loisirs'],
   array['Fauteuil roulant','Mobilité réduite'], null),
  ('Marché de Wazemmes',
   'Grand marché populaire, gastronomie locale et ambiance.',
   'Place de la Nouvelle Aventure', 'Lille', 50.62490, 3.05220,
   array['Gastronomie','Promenade','Loisirs'],
   array['Difficulté à marcher'], null),
  ('Opéra de Lille',
   'Spectacles d''opéra, de danse et concerts, boucle magnétique en salle.',
   'Place du Théâtre', 'Lille', 50.63770, 3.06330,
   array['Spectacles','Culture','Patrimoine'],
   array['Fauteuil roulant','Mobilité réduite','Déficience auditive'], null);
