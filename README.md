# Estimer le prix du neuf par quartier dans le Nord : un outil d'aide à la décision pour un promoteur (DVF 2022-2023)

Projet d'analytics engineering construit avec **dbt** et **DuckDB** sur les transactions immobilières publiques (DVF) du département du Nord (59), rattachées aux quartiers (IRIS) par jointure spatiale.

**Rôle simulé : promoteur immobilier.** Il doit décider où lancer un programme de logements neufs, et ne dispose que des transactions passées. Le livrable est une estimation prudente du prix du neuf au m² par quartier (pire cas, cas médian, meilleur cas), accompagnée du volume de ventes et d'un indicateur de fiabilité.

**Site en ligne : [https://raphaelramah.github.io/projet-dvf/](https://raphaelramah.github.io/projet-dvf/)** (dashboard, documentation dbt, qualité des données, explorateur SQL). Le même site est aussi publié sur [Netlify](https://projet-dvf-nord-raphael.netlify.app/).

## Résultat

Sur 1 345 quartiers du Nord, 57 ont au moins 10 ventes de logements neufs de type connu : ce sont les seuls pour lesquels un prix est affiché.

Les prix médians de ces 57 quartiers vont de 2 418 à 6 479 €/m² ; la moitié se situe entre 3 443 et 4 397 €/m², et la médiane est à 4 022 €/m². Exemple de lecture : les trois quartiers au prix médian le plus élevé :

| Quartier | Prix médian au m² | Ventes | Programmes probables |
|---|---|---|---|
| Lille Centre 6 (Lille) | 6 479 € | 15 | 1 |
| Lille Centre 19 (Lille) | 6 042 € | 21 | 2 |
| Grand Boulevard 2 (La Madeleine) | 5 476 € | 51 | 1 |

Ces trois quartiers reposent chacun sur une ou deux parcelles, donc sur un ou deux programmes : leurs prix sont à lire comme des ordres de grandeur. Le détail (P10, P90, classement des 15 premiers) est dans le dashboard.

**Comment lire le résultat.** Le classement par prix médian met en tête des quartiers qui reposent sur peu de programmes. Pour fonder une hypothèse de prix, un promoteur prudent regarde plutôt le pire cas (P10) des quartiers qui reposent sur plusieurs parcelles. Parmi ceux qui ont au moins 3 parcelles, les meilleurs pires cas se situent entre 2 700 et 4 200 €/m² : Berckem-Kléber-Saint-Charles 3 à La Madeleine (P10 à 4 206 €/m², 46 ventes), École-Béguinage à Saint-André-lez-Lille (3 908 €/m²), Breucq à Villeneuve-d'Ascq (3 532 €/m²), et deux marchés profonds à Valenciennes (Saint-Michel, 130 ventes) et Marquette-lez-Lille (Lommelet, 126 ventes), autour de 3 000 €/m². Le nombre de parcelles est un indicateur approché du nombre de programmes : un même programme peut s'étendre sur plusieurs parcelles.

## Sommaire

- [Résultat](#résultat)
- [La question métier](#la-question-métier)
- [Les données](#les-données)
- [Architecture du projet](#architecture-du-projet)
- [Choix de modélisation](#choix-de-modélisation)
- [Qualité et tests](#qualité-et-tests)
- [Le dashboard](#le-dashboard)
- [CI/CD](#cicd)
- [Lancer le projet](#lancer-le-projet)
- [Limites](#limites)
- [Sources](#sources)

## La question métier

Le projet adopte le point de vue d'un promoteur de logements collectifs qui cherche un quartier du Nord où lancer un programme neuf vendu sur plan (VEFA).

### Le raisonnement du promoteur

Un promoteur achète un terrain, y fait construire des logements et les vend, souvent avant la fin des travaux (VEFA). Il ne gagne de l'argent que si ce qu'il encaisse dépasse ce qu'il dépense : ventes moins terrain moins construction. Avant d'acheter, il se pose trois questions :

1. À quel prix puis-je vendre le m² neuf dans ce quartier ?
2. Combien me coûte le terrain dans ce même quartier ?
3. Combien de logements puis-je espérer vendre, et vite ?

DVF renseigne les prix de vente du neuf, les prix des terrains et le nombre de ventes, mais pas le coût de construction. Ce projet traite les questions 1 et 3, c'est-à-dire le côté ventes. Les deux se lisent ensemble, et sous 10 ventes le prix n'est pas affiché.

Le promoteur engage des capitaux importants sur plusieurs années. Cinq principes en découlent :

- il décide sur un risque et non sur une moyenne : pire cas, cas médian, meilleur cas (P10, P50, P90), car le minimum et le maximum sont trop sensibles à une vente atypique. P10 est le prix en dessous duquel se font 10 % des ventes, P90 celui au-dessus duquel se font les 10 % les plus chères ;
- il se méfie d'un chiffre fondé sur peu de ventes, ou sur les ventes d'un seul programme, qui se ressemblent et ne sont pas indépendantes ;
- il préfère sous-estimer le marché que le surestimer : compter un terrain comme un logement rendrait un quartier plus liquide qu'il ne l'est ;
- il vend des appartements : maisons, locaux commerciaux et ventes en bloc sont exclus ;
- il lit le prix et le volume ensemble : un prix élevé sur très peu de ventes ne dit presque rien.

### Limites de lecture

Le nombre de ventes indique la profondeur du marché, pas la vitesse d'écoulement : DVF donne la date de la vente, pas le temps qu'elle a pris. Le prix de vente ne suffit pas à juger la rentabilité d'une opération (voir [Limites](#limites)).

## Les données

| Source | Contenu | Chargement |
|---|---|---|
| **DVF** (`geo-dvf`, DGFiP via data.gouv.fr) | Transactions immobilières, avec latitude et longitude | Macro `load_dvf` en `on-run-start`, table `main.dvf` |
| **Contours IRIS** (IGN / INSEE) | 1 345 quartiers du Nord, au format WKT | Seed `iris_59.csv` |

Périmètre : département 59, années 2022 et 2023.

**Définition du « neuf ».** Une vente est considérée comme neuve quand sa nature de mutation est une vente en l'état futur d'achèvement (VEFA). Cela représente 5 529 ventes. Parmi elles, 5 458 ont des coordonnées et 5 453 tombent dans un seul quartier. Les 5 ventes situées à cheval sur deux quartiers sont exclues des chiffres : trop rares (0,09 % des ventes géolocalisées) pour justifier une règle d'attribution arbitraire, et sans effet mesurable sur les médianes.

**Le piège principal de DVF** : une transaction (`id_mutation`) peut contenir plusieurs locaux et plusieurs parcelles. Le fichier a une ligne par combinaison, et le prix de la transaction est répété sur chaque ligne. Sommer ou compter les lignes fausse donc les prix et les volumes. Tout le modèle est construit pour travailler à la bonne granularité : **une ligne par vente**.

## Architecture du projet

```
real_estate_analysis/
├── models/
│   ├── staging/        # nettoyage et typage des sources (stg_dvf, stg_geospacial_coordinates)
│   ├── intermediate/   # une ligne par vente, et rattachement au quartier
│   │   ├── int_dvf_mutations.sql
│   │   └── int_dvf_mutations_iris.sql
│   └── marts/
│       └── fct_neuf_par_iris.sql   # le modèle final : une ligne par quartier
├── macros/             # load_dvf
├── seeds/              # iris_59.csv
├── tests/              # tests singuliers sur le modèle final
└── charts/             # dashboard (dbt Charts)
```

| Modèle | Grain | Rôle |
|---|---|---|
| `int_dvf_mutations` | une ligne par vente | Prix, surfaces, date, nature, **catégorie de vente** (logement connu, logement probable, indéterminé, autre) |
| `int_dvf_mutations_iris` | une ligne par vente | Rattachement de chaque vente à son quartier par jointure spatiale, avec un **statut** (`rattache`, `a_cheval`, `hors_contour`, `sans_coordonnees`) |
| `fct_neuf_par_iris` | une ligne par quartier | Effectifs, prix au m² (P10, médiane, P90), indicateur de fiabilité |

Le projet compte 5 modèles en 3 couches : 2 en staging, 2 en intermediate et 1 mart. Il n'y a qu'un seul mart parce qu'il ne couvre que le côté ventes du calcul du promoteur. Le prix du foncier et la marge apparente ajouteront un modèle et un second mart.

### Colonnes de `fct_neuf_par_iris`

| Colonne | Contenu |
|---|---|
| `code_iris`, `nom_iris`, `code_insee`, `nom_commune` | Identification du quartier |
| `seuil_atteint` | `true` si le quartier a au moins 10 ventes de logements connus |
| `nb_ventes_connues` | Ventes dont le type de logement est connu |
| `nb_ventes_logements` | Ventes de logements, connus et probables |
| `nb_parcelles` | Parcelles distinctes : permet de voir si un quartier repose sur un seul programme |
| `ticket_median` | Prix médian d'une vente |
| `prix_m2_p10`, `prix_m2_p50`, `prix_m2_p90` | Pire cas, médiane et meilleur cas du prix au m² |

Quand le seuil n'est pas atteint, les prix et le ticket sont vides (`NULL`) : les effectifs restent visibles.

## Choix de modélisation

**Niveau d'analyse : le quartier (IRIS).** Chaque vente est rattachée au quartier qui la contient. Une vente sans quartier identifiable est écartée. Il n'y a **pas de repli sur la commune** : mélanger deux niveaux de lecture dans un même classement le rendrait incomparable. Le coût de ce choix a été mesuré : 57 quartiers sur 1 345 atteignent le seuil.

**Période : 2022 et 2023 regroupées.** Avec deux années séparées, très peu de quartiers atteignent le seuil. Les deux années sont donc analysées ensemble. Le modèle ne propose pas de prix « par an » et ne permet pas de lire une évolution.

**Seuil de fiabilité : 10 ventes de logements connus.** En dessous, le quartier apparaît sans prix. Le principe retenu : mieux vaut ne rien afficher qu'afficher un chiffre fragile, et préférer sous-estimer que sur-estimer un prix pour une décision d'investissement.

**Prix retenu.** Le prix au m² est calculé sur les ventes dont le type de logement est connu, avec une surface bâtie de logements. Les valeurs hors de la fourchette 1 000 à 10 000 €/m² sont écartées comme aberrantes. Le modèle restitue la **médiane** avec **P10 et P90** (pire et meilleur cas) plutôt qu'une moyenne, qu'une vente atypique suffit à déformer. Ces bornes et le seuil sont des variables dbt (`prix_m2_min`, `prix_m2_max`, `seuil_ventes`), modifiables sans toucher au SQL.

**Ventes et programmes.** Le seuil compte des ventes, pas des programmes. Dans beaucoup de quartiers, les ventes viennent d'une seule opération de promotion : `nb_parcelles` sert à le repérer. Un quartier à 12 ventes sur une seule parcelle est un signal plus faible qu'un quartier à 12 ventes sur 6 parcelles.

### Décisions et alternatives écartées

| Décision | Alternative écartée | Pourquoi |
|---|---|---|
| Quartier (IRIS) seul | Repli sur la commune quand le quartier est trop petit | Deux niveaux de lecture dans un même classement ne sont pas comparables |
| 2022 et 2023 regroupées | Une analyse par année | Trop peu de quartiers atteignent le seuil année par année |
| Seuil de 10 ventes | 5 ventes, ou 20 ventes | À 5, plus de quartiers mais un prix plus fragile ; à 20, seulement 31 quartiers. 10 est un compromis, pas une vérité statistique |
| Médiane, P10 et P90 | Moyenne | Une vente atypique suffit à déformer une moyenne |
| Prix vide sous le seuil | Afficher le prix avec un avertissement | Un chiffre affiché est lu, même avec un avertissement |
| Une ligne par vente en amont | Travailler sur les lignes DVF brutes | Une vente peut occuper plusieurs lignes : on fausserait prix et volumes |

**Ce que le seuil change concrètement.** Mesuré sur 1 834 ventes de logements connus rattachées à un quartier (136 quartiers ont au moins une vente) :

| Seuil | Quartiers retenus | Part des ventes couvertes |
|---|---|---|
| 1 | 136 | 100 % |
| 5 | 81 | 94 % |
| **10** | **57** | **86 %** |
| 20 | 31 | 68 % |

Avec peu de ventes, le P90 se rapproche du maximum observé et peut surestimer le meilleur cas : c'est une raison de plus de relever le seuil.

## Qualité et tests

Le projet est validé par `dbt build` (tous les modèles et tous les tests).

**Tests génériques** : unicité et non-nullité des clés (`id_mutation`, `code_iris`), valeurs autorisées sur la catégorie de vente et sur le statut de rattachement.

**Tests singuliers** (dossier `tests/`) sur le modèle final :

| Test | Ce qu'il vérifie |
|---|---|
| `assert_prix_m2_dans_les_bornes` | Les prix sont dans la fourchette retenue et P10 ≤ P50 ≤ P90 |
| `assert_pas_de_double_comptage` | La somme des ventes par quartier égale le nombre de ventes rattachées dans le modèle intermédiaire : la jointure spatiale ne duplique aucune vente |
| `assert_pas_de_prix_sous_le_seuil` | Aucun prix n'est affiché quand le seuil n'est pas atteint |

Le suivi quotidien de la qualité est assuré par **Elementary**. La revue de structure du projet est assurée par **dbt-project-evaluator** (zéro avertissement, trois exceptions documentées : voir [Limites](#limites)).

## Le dashboard

Le tableau de bord, construit avec **dbt Charts** et publié sur [le site du projet](https://raphaelramah.github.io/projet-dvf/), est décrit dans `real_estate_analysis/charts/prix_neuf.yml`. Il affiche :

- le nombre de quartiers fiables sur le total, avec le rappel qu'un quartier correspond souvent à un seul programme ;
- le classement des 15 quartiers les plus chers parmi ceux qui atteignent le seuil ;
- pour chacun, le prix médian, P10 et P90, le nombre de ventes et le nombre de programmes probables.

Pour le consulter en local, depuis `real_estate_analysis/` :

```bash
dct validate
dct serve --detach --port 8080
# puis ouvrir http://localhost:8080/prix_neuf/
dct serve --stop --port 8080
```

## CI/CD

Les workflows GitHub Actions (`.github/workflows/`) s'exécutent automatiquement :

| Quand | Ce qui tourne |
|---|---|
| Pull request | Lint SQL (SQLFluff), `dbt build` avec tests sur la cible `ci`, revue de structure (dbt-project-evaluator) |
| Push sur `main` | Déploiement en preprod |
| Version (`v*`) | Déploiement en prod |
| Chaque jour | `dbt build` et rapport de qualité Elementary |

Le site Netlify, qui affiche les dashboards de preprod et de prod, est déployé par le workflow « CD - Deploy site », lancé à la main (« Run workflow ») après un déploiement de preprod ou de prod.

## Lancer le projet

Prérequis : [uv](https://docs.astral.sh/uv/), Git.

```bash
git clone git@github.com:raphaelramah/projet-dvf.git
cd projet-dvf

uv venv --python 3.12
uv pip install -r requirements.txt
source .venv/bin/activate        # Windows : .venv\Scripts\Activate.ps1

cd real_estate_analysis
dbt deps
dbt build
```

Au premier `dbt build`, la base `dev.duckdb` est créée et les données DVF sont téléchargées automatiquement. Le périmètre se règle avec les variables `dvf_departements`, `dvf_years` et `dvf_reload`.

Pour explorer le résultat :

```bash
duckdb -ui real_estate_analysis/dev.duckdb
```

```sql
select nom_iris, nom_commune, nb_ventes_connues, nb_parcelles,
       prix_m2_p10, prix_m2_p50, prix_m2_p90
from fct_neuf_par_iris
where seuil_atteint
order by prix_m2_p50 desc;
```

> Fermer l'interface DuckDB avant de relancer dbt : elle verrouille le fichier `dev.duckdb`.

## Limites

**Ce que les données ne permettent pas de conclure.** DVF ne contient ni coûts de travaux, ni constructibilité réelle d'un terrain (PLU), ni frais et fiscalité. Le prix lu ici est un **prix de marché du neuf observé**, pas une marge d'opération.

**Limites connues du modèle**
- 57 quartiers sur 1 345 seulement atteignent le seuil : le classement ne couvre pas tout le territoire.
- Le seuil compte des ventes et non des programmes.
- Pas de lecture par année (deux années regroupées). Un éventuel effet de prix entre 2022 et 2023 n'est pas mesuré.
- Seules 33,7 % des ventes de neuf permettent de calculer un prix au m² (surface de logement connue). Les prix reposent donc sur un tiers des ventes : si ce tiers diffère des autres (type de logement, programme), le prix peut s'en écarter.
- `dbt-project-evaluator` ne signale plus aucun avertissement, mais trois exceptions sont documentées dans `real_estate_analysis/seeds/dbt_project_evaluator_exceptions.csv` : pas de contrôle de fraîcheur de la source (historique chargé une fois), pas de clé primaire sur `stg_dvf` (une ligne par lot de transaction), et une jointure volontaire dans `fct_neuf_par_iris`, protégée par trois tests singuliers.
- Le côté foncier (prix du terrain) et l'écart apparent entre prix de vente et prix du foncier ne sont pas traités : le projet couvre le côté ventes.
- Quelques ventes isolées (surfaces de terrain extrêmes, appariements de ventes suspects) restent à examiner.

## Sources

- DVF géolocalisé : [data.gouv.fr](https://files.data.gouv.fr/geo-dvf/)
- Contours IRIS : IGN et INSEE
