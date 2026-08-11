# FinTrust

Base de travail des exercices 2.1 EX03 et 2.3 EX03, et des démos de modélisation des chapitres
3.1 → 3.3 du cours SQL BC01-DAT01-01.
**3 clients, 4 comptes, 4 commerçants, 10 transactions** (juin 2025).

Connexion, commandes et écarts SQLite → PostgreSQL : voir le [README racine](../../README.md).
Console : `make psql DB=fintrust`.

## Le schéma

```
clients (3)
    │
    ▼
accounts (4)            merchants (4)
    │                        │
    └────────┬───────────────┘
             ▼
      transactions (10)   ← amount SIGNÉ : négatif = débit
```

| Table | Une ligne = | NULL notable |
|---|---|---|
| `clients` | un client titulaire | — |
| `accounts` | un compte bancaire | — |
| `merchants` | un commerçant | — |
| `transactions` | une transaction | `merchant_id` (virements internes : tx 1, 5, 8, 9) |

Deux vues : `transactions_typed` (mêmes données, vraie `DATE`) et `v_signed_amounts_demo` (la démo
des montants signés).

## Premier point pédagogique : `amount` est signé

`SUM(amount)` donne le **solde net**, pas le volume échangé — les débits annulent les crédits.
`SELECT * FROM v_signed_amounts_demo;` met les quatre lectures côte à côte :

| Lecture | Résultat (`status = 'completed'`) |
|---|---|
| `SUM(amount)` brut | `3651.10` — le net |
| crédits seuls | `4600.00` |
| débits seuls | `-948.90` |
| `SUM(ABS(amount))` | `5548.90` — le volume réel |

Sans le filtre de statut, le net tombe à `3440.90` : `pending` et `failed` ne sont pas des flux.

Les transactions 8 et 9 sont les deux faces d'un même virement interne (`-300` puis `+300`, sans
commerçant) : elles s'annulent dans `SUM(amount)`.

## Second point pédagogique : les cardinalités sont dans les données

Deux cas sont là **exprès**, pour que le MCD du chapitre 3.1 soit vérifiable sur pièces :

| Cas | Ce qu'il illustre |
|---|---|
| **Alice Durand possède deux comptes** (`1` courant, `4` livret) | le `1,n` de « un client possède un ou plusieurs comptes » |
| **Son livret n'a aucune transaction** | le `0,n` de « un compte enregistre zéro ou plusieurs transactions » |

```sql
SELECT c.client_name, a.account_id, a.account_type, COUNT(t.transaction_id) AS nb_transactions
FROM clients c
JOIN accounts a ON a.client_id = c.client_id
LEFT JOIN transactions t ON t.account_id = a.account_id
GROUP BY c.client_name, a.account_id, a.account_type
ORDER BY c.client_name, a.account_id;
```

Ne « nettoyez » pas ces deux lignes : le contrôle de chargement échoue si l'une disparaît.

## Les choix de portage

**Le titulaire est une entité à part.** `accounts` portait auparavant une colonne `customer_name`.
Elle a été remplacée par `client_id`, clé étrangère vers `clients` : c'est le MCD FinTrust du
chapitre 3.1 (quatre entités, dont *CLIENT possède 1,n COMPTE*), que le MLD du 3.2 et la
normalisation du 3.3 traduisent désormais à l'identique. L'ancienne forme créait aussi une asymétrie
inexpliquée avec ShopFlow, qui a bien un `customers` séparé.

**`amount` est en `NUMERIC(12,2)`**, là où la plateforme utilise `REAL`. Les solutions du cours
écrivent `ROUND(SUM(amount), 2)` et PostgreSQL n'a pas de `round(double precision, integer)` : en
`double precision`, la requête échouerait. `NUMERIC` fait passer les solutions telles quelles et
supprime les arrondis flottants.

**`opened_at` et `transaction_date` restent en TEXT** (`'YYYY-MM-DD'`) — même arbitrage que
`scheduled_at` dans [CareAccess](../careaccess/). `transactions_typed` expose la vraie `DATE`.

Le chapitre 3.3 part d'une table à plat `releve` (`transaction_id, account_id, client_name,
account_type, amount, status`) pour dérouler la normalisation : d'abord la 3NF par extraction du
compte, puis l'extraction du client — que la 3NF ne réclame pas, faute d'identifiant, et que seule
la modélisation impose. C'est un support papier, `releve` n'est pas dans la base.

## Les deux exercices du cours

Les solutions n'interrogent que `transactions`, sans jointure : l'ajout de `clients` ne change
aucune de leurs sorties.

| Exercice | Résultat attendu |
|---|---|
| 2.1 EX03 — crédits / débits / net | `4600.00` · `-948.90` · `3651.10` |
| 2.3 EX03 — ventilation par compte | 3 lignes (comptes `1`, `2`, `3`) — le livret d'Alice n'y figure pas, faute de transaction |
