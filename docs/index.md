---
hide:
  - toc
---

<div class="hero" markdown>

# Prix du neuf par quartier dans le Nord

**Un outil d'aide à la décision pour un promoteur** : estimer prudemment le prix du neuf au m² et le volume de ventes de chaque quartier du Nord (59), à partir des transactions immobilières publiques (DVF 2022-2023), avec dbt et DuckDB.

[:material-chart-bar: Voir le dashboard](charts/index.html){ .md-button .md-button--primary }
[:material-github: Code et README](https://github.com/raphaelramah/projet-dvf){ .md-button }

<span class="env-line">Environnement <span class="env-badge env-__ENV__">__ENV__</span> · voir aussi le site [__OTHER_ENV__](../__OTHER_ENV__/index.html)</span>

</div>

## La question

Un promoteur décide sur un risque, pas sur une moyenne : à quel prix peut-il raisonnablement vendre le m² neuf dans un quartier, et combien de logements peut-il espérer y vendre ? Le projet répond avec le pire cas, le cas médian et le meilleur cas (P10, P50, P90), le nombre de ventes et un seuil de fiabilité.

**Le résultat en une ligne.** Sur 1 345 quartiers, 57 ont au moins 10 ventes de logements neufs de type connu et affichent un prix, de 2 418 à 6 479 €/m² (médiane 4 022 €/m²). Les quartiers du haut du classement reposent souvent sur un ou deux programmes : leurs prix sont à lire comme des ordres de grandeur.

<div class="flow">
  <div class="step"><strong>DVF</strong><span>données ouvertes</span></div>
  <div class="arrow">→</div>
  <div class="step"><strong>dbt</strong><span>staging, intermediate, marts</span></div>
  <div class="arrow">→</div>
  <div class="step"><strong>DuckDB</strong><span>un fichier par environnement</span></div>
  <div class="arrow">→</div>
  <div class="step"><strong>Ce site</strong><span>dashboard, docs, qualité, explorateur</span></div>
</div>

<div class="grid cards" markdown>

- :material-chart-bar:{ .lg .middle } **[Dashboard](charts/index.html)**

    Classement des quartiers par prix du neuf, avec P10, P90, nombre de ventes et de programmes.

- :material-file-tree:{ .lg .middle } **[Documentation dbt](dbt-docs/index.html)**

    Modèles, colonnes, tests et lineage.

- :material-shield-check:{ .lg .middle } **[Qualité des données](qualite-donnees.html)**

    Résultats des tests et historique des exécutions (Elementary).

- :material-database-search:{ .lg .middle } **[Explorateur SQL](explorer.html)**

    Interrogez les données depuis votre navigateur. Les grosses tables sont échantillonnées : pas de conclusion chiffrée à tirer d'une requête ici.

</div>

## Limites

Ce projet couvre le côté **ventes** du calcul d'un promoteur. Le prix du terrain et l'écart apparent avec le prix de vente ne sont pas encore traités, et DVF ne contient ni coûts de construction ni constructibilité réelle. Le détail des choix de modélisation et des limites est dans le [README du projet](https://github.com/raphaelramah/projet-dvf#readme).
