-- =====================================================================
-- MODÈLE : int_dvf_mutations_iris
-- But    : rattacher chaque vente à son quartier (IRIS) grâce à ses coordonnées GPS
-- Grain  : une ligne = une mutation (une vente), clé id_mutation
-- Règle  : code_iris n'est rempli que si TOUS les points de la vente tombent
--          dans un seul quartier. Les ventes à cheval sur plusieurs quartiers
--          n'ont pas de code_iris (décision du 8 décembre).
-- =====================================================================

{{ config(tags="intermediate") }}

-- Étape 1 : les points GPS distincts de chaque vente
-- (une vente de plusieurs parcelles peut avoir plusieurs points)
with points as (
    select distinct id_mutation, longitude, latitude
    from {{ ref('stg_dvf') }}
    where longitude is not null
      and latitude is not null
),

-- Étape 2 : pour chaque point, le quartier dans lequel il tombe
-- st_point(longitude, latitude) : attention à l'ordre, longitude d'abord
-- st_within(point, contour) : vrai si le point est à l'intérieur du contour
-- left join : on garde aussi les points qui ne tombent dans aucun quartier
points_iris as (
    select p.id_mutation,
           i.code_iris
    from points p
    left join {{ ref('stg_geospacial_coordinates') }} i
           on st_within(st_point(cast(p.longitude as double),
                                 cast(p.latitude as double)), i.geom)
),

-- Étape 3 : par vente, combien de quartiers distincts ?
-- count(distinct ...) ignore les valeurs vides : 0 veut dire "aucun quartier trouvé"
par_mutation as (
    select id_mutation,
           count(distinct code_iris) as nb_iris,
           min(code_iris)            as un_code_iris   -- sert seulement quand nb_iris = 1
    from points_iris
    group by id_mutation
)

-- Étape 4 : une ligne par vente, y compris celles sans coordonnées
-- (on part de int_dvf_mutations pour ne perdre aucune vente)
select m.id_mutation,
       pm.id_mutation is not null as a_des_coordonnees,
       coalesce(pm.nb_iris, 0)    as nb_iris,
       case when pm.nb_iris = 1 then pm.un_code_iris end as code_iris,
       case
           when pm.id_mutation is null then 'sans_coordonnees'
           when pm.nb_iris = 0         then 'hors_contour'
           when pm.nb_iris = 1         then 'rattache'
           else                             'a_cheval'
       end as statut_iris
from {{ ref('int_dvf_mutations') }} m
left join par_mutation pm
       on m.id_mutation = pm.id_mutation