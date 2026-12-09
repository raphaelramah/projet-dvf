-- TEST : les prix au m² affichés respectent la règle 2 et sont rangés dans l'ordre
-- Ce test renvoie les IRIS anormaux. Aucune ligne = le test passe.
select
    code_iris,
    prix_m2_p10,
    prix_m2_p50,
    prix_m2_p90
from {{ ref('fct_neuf_par_iris') }}
where
    -- un prix hors des bornes de la règle 2
    prix_m2_p10 < {{ var('prix_m2_min', 1000) }}
    or prix_m2_p90 > {{ var('prix_m2_max', 10000) }}
    -- pire cas, médian et meilleur cas doivent être dans l'ordre
    or prix_m2_p10 > prix_m2_p50
    or prix_m2_p50 > prix_m2_p90
