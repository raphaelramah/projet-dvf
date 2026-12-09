-- =====================================================================
-- MODÈLE : fct_neuf_par_iris
-- But    : un tableau lisible par le promoteur, une ligne par IRIS (quartier)
-- Règle  : les chiffres (prix, ticket) ne sont affichés que si l'IRIS a au
--          moins 10 ventes de logements connus (2022 et 2023 regroupées).
--          Sinon les effectifs restent visibles mais les prix sont vides.
-- Règle 2 (qualité) : le prix au m² est calculé seulement entre 1 000 et
--          10 000 €/m². Les ventes hors bornes restent dans le volume.
-- =====================================================================

{{ config(tags="marts") }}

-- Les trois réglages sont des variables dbt : on peut les changer sans toucher au code
{% set seuil_ventes = var('seuil_ventes', 10) %}
{% set prix_m2_min = var('prix_m2_min', 1000) %}
{% set prix_m2_max = var('prix_m2_max', 10000) %}

-- Étape 1 : les ventes de logements (connus et probables) rattachées à un seul IRIS
with ventes as (
    select
        mutations.id_mutation,
        mutations.categorie_vente,
        mutations.valeur_fonciere,
        rattachement.code_iris,
        -- prix au m² retenu : logements connus uniquement, et seulement entre les bornes
        case
            when
                mutations.categorie_vente = 'logement_connu'
                and mutations.surface_bati_logements > 0
                and mutations.valeur_fonciere / mutations.surface_bati_logements
                between {{ prix_m2_min }} and {{ prix_m2_max }}
                then mutations.valeur_fonciere / mutations.surface_bati_logements
        end as prix_m2_retenu
    from {{ ref('int_dvf_mutations') }} as mutations
    inner join {{ ref('int_dvf_mutations_iris') }} as rattachement
        on mutations.id_mutation = rattachement.id_mutation
    where
        mutations.categorie_vente in ('logement_connu', 'logement_probable')
        and rattachement.statut_iris = 'rattache'
),

-- Étape 2 : les chiffres de chaque IRIS
stats_iris as (
    select
        code_iris,
        count(*) filter (where categorie_vente = 'logement_connu') as nb_ventes_connues,
        count(*) as nb_ventes_logements,
        round(median(valeur_fonciere)) as ticket_median,
        count(prix_m2_retenu) as nb_ventes_prix,
        round(quantile_cont(prix_m2_retenu, 0.1)) as prix_m2_p10,
        round(quantile_cont(prix_m2_retenu, 0.5)) as prix_m2_p50,
        round(quantile_cont(prix_m2_retenu, 0.9)) as prix_m2_p90
    from ventes
    group by code_iris
),

-- Étape 3 : les parcelles des lignes de logement de chaque vente
parcelles as (
    select distinct
        id_mutation,
        id_parcelle
    from {{ ref('stg_dvf') }}
    where type_local in ('Maison', 'Appartement')
),

-- Étape 4 : le nombre de parcelles distinctes derrière les logements connus
-- (calculé à part : joindre les parcelles aux stats fausserait les comptes)
parcelles_iris as (
    select
        ventes.code_iris,
        count(distinct parcelles.id_parcelle) as nb_parcelles
    from ventes
    inner join parcelles
        on ventes.id_mutation = parcelles.id_mutation
    where ventes.categorie_vente = 'logement_connu'
    group by ventes.code_iris
)

-- Étape 5 : une ligne par IRIS du département ; prix vides sous le seuil
select
    contours.code_iris,
    contours.nom_iris,
    contours.code_insee,
    contours.nom_commune,
    coalesce(stats_iris.nb_ventes_connues, 0) >= {{ seuil_ventes }} as seuil_atteint,
    coalesce(stats_iris.nb_ventes_connues, 0) as nb_ventes_connues,
    coalesce(stats_iris.nb_ventes_logements, 0) as nb_ventes_logements,
    coalesce(parcelles_iris.nb_parcelles, 0) as nb_parcelles,
    case
        when stats_iris.nb_ventes_connues >= {{ seuil_ventes }}
            then stats_iris.ticket_median
    end as ticket_median,
    stats_iris.nb_ventes_prix,
    case
        when stats_iris.nb_ventes_connues >= {{ seuil_ventes }}
            then stats_iris.prix_m2_p10
    end as prix_m2_p10,
    case
        when stats_iris.nb_ventes_connues >= {{ seuil_ventes }}
            then stats_iris.prix_m2_p50
    end as prix_m2_p50,
    case
        when stats_iris.nb_ventes_connues >= {{ seuil_ventes }}
            then stats_iris.prix_m2_p90
    end as prix_m2_p90
from {{ ref('stg_geospacial_coordinates') }} as contours
left join stats_iris
    on contours.code_iris = stats_iris.code_iris
left join parcelles_iris
    on contours.code_iris = parcelles_iris.code_iris
