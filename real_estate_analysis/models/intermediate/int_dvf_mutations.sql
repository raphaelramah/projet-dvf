-- =====================================================================
-- MODÈLE : int_dvf_mutations
-- Grain  : une ligne = une mutation (une vente), clé id_mutation
-- Colonne categorie_vente : classification des ventes de neuf
-- Règle 1 (nouveau) : le logement doit faire au moins 50 % de la
--                     surface bâtie, sinon la vente passe en "autre"
-- =====================================================================

{{ config(tags="intermediate") }}

-- Étape 1 : informations propres à la vente (identiques sur chaque ligne)
with mutations as (
    select
        id_mutation,
        max(date_mutation) as date_mutation,
        max(nature_mutation) as nature_mutation,
        max(valeur_fonciere) as valeur_fonciere
    from {{ ref('stg_dvf') }}
    group by id_mutation
),

-- Étape 2 : parcelles distinctes (la surface est répétée sur chaque ligne)
terrains as (
    select distinct
        id_mutation,
        id_parcelle,
        nature_culture,
        nature_culture_speciale,
        surface_terrain
    from {{ ref('stg_dvf') }}
),

-- Étape 3 : surface de terrain totale par vente
surfaces_terrain as (
    select
        id_mutation,
        sum(surface_terrain) as surface_terrain_totale
    from terrains
    group by id_mutation
),

-- Étape 4 : ce que contient chaque vente, côté locaux
types_locaux as (
    select
        id_mutation,
        -- vrai si AUCUNE ligne de la vente n'a de type de local
        bool_and(type_local is null) as aucun_type_local,
        -- surface bâtie des logements (maisons et appartements)
        sum(case
            when type_local in ('Maison', 'Appartement')
                then surface_reelle_bati
        end) as surface_bati_logements,
        -- (nouveau) surface bâtie des autres locaux (commerces, industriels...)
        sum(case
            when type_local not in ('Maison', 'Appartement')
                then surface_reelle_bati
        end) as surface_bati_autres_locaux
    from {{ ref('stg_dvf') }}
    group by id_mutation
)

-- Étape 5 : assemblage, avec la catégorie (seulement pour le neuf)
select
    mutations.id_mutation,
    mutations.date_mutation,
    mutations.nature_mutation,
    mutations.valeur_fonciere,
    surfaces_terrain.surface_terrain_totale,
    types_locaux.surface_bati_logements,
    case
        -- on ne classe que les ventes de neuf (VEFA)
        when mutations.nature_mutation <> 'Vente en l''état futur d''achèvement'
            then null
        -- logement majoritaire : au moins 50 % de la surface bâtie
        when
            coalesce(types_locaux.surface_bati_logements, 0) > 0
            and types_locaux.surface_bati_logements
            / (
                types_locaux.surface_bati_logements
                + coalesce(types_locaux.surface_bati_autres_locaux, 0)
            ) >= 0.5
            then 'logement_connu'
        -- (nouveau) logement présent mais minoritaire : vente dominée par des locaux commerciaux
        when coalesce(types_locaux.surface_bati_logements, 0) > 0
            then 'autre'
        -- aucun type de local et aucun terrain : probablement un logement
        when
            types_locaux.aucun_type_local
            and coalesce(surfaces_terrain.surface_terrain_totale, 0) = 0
            then 'logement_probable'
        -- aucun type de local mais un terrain : peut-être un terrain à bâtir
        when types_locaux.aucun_type_local
            then 'indetermine'
        -- tout le reste (commerces, dépendances...)
        else 'autre'
    end as categorie_vente
from mutations
left join surfaces_terrain on mutations.id_mutation = surfaces_terrain.id_mutation
left join types_locaux on mutations.id_mutation = types_locaux.id_mutation
