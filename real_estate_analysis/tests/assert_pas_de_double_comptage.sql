-- TEST : aucune vente n'est comptée deux fois, ni perdue, dans le modèle final
-- Le total des ventes par IRIS doit égaler le nombre de ventes de logements
-- (connus et probables) rattachées à un seul IRIS.
with attendu as (
    select count(*) as nb_ventes
    from {{ ref('int_dvf_mutations') }} as mutations
    inner join {{ ref('int_dvf_mutations_iris') }} as rattachement
        on mutations.id_mutation = rattachement.id_mutation
    where
        mutations.categorie_vente in ('logement_connu', 'logement_probable')
        and rattachement.statut_iris = 'rattache'
),

obtenu as (
    select sum(nb_ventes_logements) as nb_ventes
    from {{ ref('fct_neuf_par_iris') }}
)

select
    attendu.nb_ventes as nb_ventes_attendu,
    obtenu.nb_ventes as nb_ventes_obtenu
from attendu
cross join obtenu
where attendu.nb_ventes <> obtenu.nb_ventes
