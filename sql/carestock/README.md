# CareStock

Base dédiée au **module 6** du cours SQL BC01-DAT01-01 : chapitre 6.1 (écrire les données,
chargement en masse) et chapitre 6.2 (contraintes & intégrité).

**3 fournisseurs, 6 médicaments, 3 livraisons, 5 lignes, 3 factures, 3 notes** — et une table
`supplier_catalog` livrée **vide**, qui est le bac à sable du chargement.

Connexion, commandes et écarts SQLite → PostgreSQL : voir le [README racine](../../README.md).
Console : `make psql DB=carestock`. Remise à l'état de référence : `make load DB=carestock`.

## Pourquoi une base à part

Le module 6 doit **éprouver** des garde-fous : provoquer une violation de `UNIQUE`, faire échouer
un `CHECK`, voir une suppression refusée, charger un fichier puis le recharger sans doublon.

Rien de tout cela n'est démontrable sur `careaccess`, `fintrust` ou `shopflow` : leurs tables ne
portent que des `PRIMARY KEY`, des `NOT NULL` et des `FOREIGN KEY`. Et surtout, **une vingtaine
d'activités déjà en ligne dépendent de leurs volumes au chiffre près** — le cours a commencé avec
des étudiants. On ne les touche pas.

CareStock est donc neuve et assumée comme **bac à sable** : l'apprenant y écrit, y casse, y
recharge. Le domaine reste l'univers CareAccess — l'approvisionnement en médicaments du réseau de
soins — pour qu'on n'ait pas à réapprendre un métier afin d'apprendre une contrainte.

## Le schéma

```
suppliers (3) ──┬──→ supplier_catalog (0)   ← VIDE : bac à sable du chargement 6.1
                │
                └──→ deliveries (3) ──┬──→ delivery_lines (5)     ON DELETE CASCADE
                                      ├──→ delivery_invoices (3)  ON DELETE RESTRICT
                                      └──→ delivery_notes (3)     ON DELETE SET NULL

medications (6) ──→ delivery_lines
```

| Table | Une ligne = | Ce qu'elle porte de particulier |
|---|---|---|
| `suppliers` | un fournisseur | `UNIQUE` sur le nom |
| `medications` | un médicament sous une forme | `UNIQUE` **composite** · `CHECK` sur liste · **l'angle mort du `CHECK`** |
| `supplier_catalog` | un produit au catalogue d'un fournisseur | `GENERATED ALWAYS AS IDENTITY` · livrée **vide** |
| `deliveries` | une livraison | `CHECK` inter-colonnes sur les dates |
| `delivery_lines` | un médicament livré | `ON DELETE CASCADE` · grain le plus fin (fan-out) |
| `delivery_invoices` | une facture | `ON DELETE RESTRICT` · montant en `NUMERIC` |
| `delivery_notes` | une note libre | `ON DELETE SET NULL` · FK nullable |

## Les témoins pédagogiques

Tous vérifiés par exécution.

| Ce qu'on veut montrer | Le témoin dans les données |
|---|---|
| `UNIQUE` **composite** ≠ `UNIQUE` par colonne | `Paracétamol` existe en `comprimé` **et** en `sirop`. Réinsérer `(Paracétamol, comprimé)` est refusé ; `(Paracétamol, injection)` est accepté. |
| **L'angle mort du `CHECK`** | `medications.dose_mg` est nullable et son `CHECK` est **nu** : les deux solutions ont `dose_mg` à `NULL` et sont passées. `CHECK (dose_mg > 0)` ne rejette que ce qui est *faux*, pas ce qui est *inconnu*. La parade est `NOT NULL`. |
| `ON DELETE RESTRICT` | la livraison 1 **a deux factures** → sa suppression est refusée |
| `ON DELETE CASCADE` + `SET NULL` | la livraison 2 **n'a aucune facture** → sa suppression réussit : ses 2 lignes disparaissent (5 → 3), sa note est détachée (1 → 2 notes sans livraison) |
| Une identité **refuse** l'id imposé | `supplier_catalog.catalog_id` est `GENERATED ALWAYS`. C'est ce refus qui impose la table de staging au chargement. |
| Fan-out | 5 lignes de livraison pour 3 livraisons |
| Anti-jointure | `BioNordic` (3) ne livre rien et n'a aucun catalogue · la note 3 est déjà détachée |

## Les choix de conception

**Toutes les contraintes sont nommées.** Le nom devient le message d'erreur, donc le diagnostic —
c'est le point de la section « nommer ses contraintes » du chapitre 6.2 :

```text
ERROR:  duplicate key value violates unique constraint "medicament_nom_forme_unique"
DETAIL:  Key (medication_name, form)=(Paracétamol, comprimé) already exists.
```

**`SERIAL` partout, sauf `supplier_catalog` en `GENERATED ALWAYS AS IDENTITY`.** `SERIAL` parce que
le chapitre doit pouvoir provoquer une violation de clé primaire en *fournissant* l'identifiant, ce
qu'une colonne d'identité refuse. `IDENTITY` sur la table d'atterrissage parce que ce refus est
précisément la raison pour laquelle on ne charge jamais un CSV directement dans sa table finale.

Le `DO $$` final **échoue bruyamment** si les volumes ne sont pas 3/6/0/3/5/3/3, ou si les deux
`dose_mg` à `NULL` ont disparu — c'est le témoin le plus fragile du lot.
