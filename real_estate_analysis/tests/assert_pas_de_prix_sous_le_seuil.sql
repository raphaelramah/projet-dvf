-- TEST : un IRIS sous le seuil de ventes n'affiche ni prix ni ticket médian
-- C'est la règle « sous-estimer plutôt que surestimer » : pas de prix fragile.
select
    code_iris,
    nb_ventes_connues,
    prix_m2_p50,
    ticket_median
from {{ ref('fct_neuf_par_iris') }}
where
    not seuil_atteint
    and (
        prix_m2_p10 is not null
        or prix_m2_p50 is not null
        or prix_m2_p90 is not null
        or ticket_median is not null
    )
