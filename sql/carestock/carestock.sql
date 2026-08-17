-- ============================================================
--  CareStock — schéma PostgreSQL
--  Base dédiée au MODULE 6 du cours SQL BC01-DAT01-01
--  (6.1 chargement en masse · 6.2 contraintes & intégrité)
-- ============================================================
--
--  POURQUOI UNE BASE À PART.
--
--  Le module 6 doit ÉPROUVER des garde-fous : provoquer une
--  violation de UNIQUE, faire échouer un CHECK, voir une suppression
--  refusée, charger un fichier et le recharger sans doublon.
--  Rien de tout cela n'est démontrable sur careaccess, fintrust ou
--  shopflow : leurs tables ne portent que des PK, des NOT NULL et
--  des FK, et surtout une vingtaine d'activités déjà en ligne
--  dépendent de leurs volumes au chiffre près. On ne les touche pas.
--
--  CareStock est donc neuve, et c'est un BAC À SABLE : l'apprenant
--  y écrit, y casse, y recharge. `make load DB=carestock` la remet
--  dans l'état décrit ici.
--
--  Domaine : l'approvisionnement en médicaments du réseau de soins
--  CareAccess. Même univers que le module 1, autre système — on ne
--  réapprend pas un métier pour apprendre une contrainte.
--
--  DEUX CHOIX DE CONCEPTION :
--
--  1. TOUTES LES CONTRAINTES SONT NOMMÉES. Le nom devient le message
--     d'erreur, donc le diagnostic (cf. activité 4969). C'est le
--     point de la section « nommer ses contraintes » du 6.2.
--
--  2. SERIAL partout, SAUF supplier_catalog en GENERATED ALWAYS AS
--     IDENTITY. SERIAL parce que le chapitre doit pouvoir provoquer
--     une violation de clé primaire en FOURNISSANT l'identifiant, ce
--     qu'une colonne d'identité refuse. IDENTITY sur la table
--     d'atterrissage parce que ce refus est précisément la raison
--     pour laquelle on ne charge jamais un CSV directement dans sa
--     table finale — c'est le point de départ du patron de staging.
-- ============================================================

DROP TABLE IF EXISTS delivery_notes    CASCADE;
DROP TABLE IF EXISTS delivery_invoices CASCADE;
DROP TABLE IF EXISTS delivery_lines    CASCADE;
DROP TABLE IF EXISTS deliveries        CASCADE;
DROP TABLE IF EXISTS supplier_catalog  CASCADE;
DROP TABLE IF EXISTS medications       CASCADE;
DROP TABLE IF EXISTS suppliers         CASCADE;

-- ------------------------------------------------------------
-- Grain : une ligne = un fournisseur (entité)
-- Démontre : UNIQUE sur une colonne NOT NULL (supplier_name), et
--            UNIQUE sur une colonne NULLABLE (contact_email) —
--            deux fournisseurs sans e-mail cohabitent, parce que
--            deux NULL ne sont pas « égaux » : ils sont inconnus.
--            C'est la logique ternaire du chapitre 1.3 appliquée à
--            une contrainte, et le seul moyen de la MONTRER.
-- ------------------------------------------------------------
CREATE TABLE suppliers (
    supplier_id   SERIAL PRIMARY KEY,
    supplier_name TEXT NOT NULL,
    country       TEXT NOT NULL,
    contact_email TEXT,               -- nullable : tous n'ont pas de contact déclaré
    CONSTRAINT fournisseur_nom_unique   UNIQUE (supplier_name),
    CONSTRAINT fournisseur_email_unique UNIQUE (contact_email)
);

COMMENT ON TABLE  suppliers               IS
  'Grain : un fournisseur. 3 lignes, dont BioNordic (3) qui ne livre rien et n''a aucun catalogue -> anti-jointure.';
COMMENT ON COLUMN suppliers.contact_email IS
  'UNIQUE mais NULLABLE : deux fournisseurs sans e-mail ne sont pas un doublon. Deux NULL ne sont pas égaux.';

-- ------------------------------------------------------------
-- Grain : une ligne = un médicament référencé (entité)
-- Démontre : UNIQUE COMPOSITE (le même nom sous deux formes est
--            légitime), CHECK sur liste de valeurs, et surtout
--            L'ANGLE MORT DU CHECK : dose_mg est nullable et son
--            CHECK est nu, donc un NULL le traverse sans violation.
-- ------------------------------------------------------------
CREATE TABLE medications (
    medication_id   SERIAL PRIMARY KEY,
    medication_name TEXT NOT NULL,
    form            TEXT NOT NULL,
    dose_mg         NUMERIC(8,2),      -- nullable : une solution n'a pas de dosage unitaire
    CONSTRAINT medicament_nom_forme_unique UNIQUE (medication_name, form),
    CONSTRAINT medicament_forme_valide
        CHECK (form IN ('comprimé', 'sirop', 'solution', 'injection')),
    CONSTRAINT medicament_dose_positive CHECK (dose_mg > 0)
);

COMMENT ON TABLE  medications         IS
  'Grain : un médicament sous une forme donnée. 6 lignes. Paracétamol existe en comprimé ET en sirop.';
COMMENT ON COLUMN medications.dose_mg IS
  'Piège volontaire : le CHECK est nu, donc un NULL le traverse sans être une violation. Il manque un NOT NULL.';

-- ------------------------------------------------------------
-- Grain : une ligne = un produit au catalogue d'un fournisseur
--
-- TABLE D'ATTERRISSAGE du chapitre 6.1. Livrée VIDE : c'est
-- l'apprenant qui la remplit, par INSERT multi-lignes, INSERT …
-- SELECT, puis \copy dans une table de staging.
--
-- GENERATED ALWAYS AS IDENTITY : le serveur attribue catalog_id et
-- REFUSE toute valeur imposée. Un CSV sans identifiant technique ne
-- peut donc pas être chargé directement ici — d'où le staging.
-- ------------------------------------------------------------
CREATE TABLE supplier_catalog (
    catalog_id      INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    supplier_id     INTEGER NOT NULL,
    medication_name TEXT    NOT NULL,
    form            TEXT    NOT NULL,
    list_price      NUMERIC(10,2),     -- nullable : un flux réel a des trous
    CONSTRAINT catalogue_fournisseur_existe
        FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id),
    CONSTRAINT catalogue_unique       UNIQUE (supplier_id, medication_name, form),
    CONSTRAINT catalogue_prix_positif CHECK (list_price IS NULL OR list_price >= 0)
);

COMMENT ON TABLE  supplier_catalog            IS
  'Grain : un produit au catalogue d''un fournisseur. Livrée VIDE — bac à sable du chargement en masse (chapitre 6.1).';
COMMENT ON COLUMN supplier_catalog.catalog_id IS
  'GENERATED ALWAYS : refuse un identifiant imposé. C''est ce refus qui impose la table de staging.';

-- ------------------------------------------------------------
-- Grain : une ligne = une livraison d'un fournisseur
--
-- PARENT des trois tables suivantes, qui portent chacune une action
-- référentielle DIFFÉRENTE : c'est le dispositif qui rend CASCADE,
-- RESTRICT et SET NULL comparables côte à côte, sur un même DELETE.
-- Démontre aussi un CHECK inter-colonnes.
-- ------------------------------------------------------------
CREATE TABLE deliveries (
    delivery_id  SERIAL  PRIMARY KEY,
    supplier_id  INTEGER NOT NULL,
    delivered_on DATE    NOT NULL,
    received_on  DATE,                 -- NULL = livraison pas encore réceptionnée
    CONSTRAINT livraison_fournisseur_existe
        FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id),
    CONSTRAINT livraison_reception_coherente
        CHECK (received_on IS NULL OR received_on >= delivered_on)
);

COMMENT ON TABLE deliveries IS
  'Grain : une livraison. 3 lignes. La 1 est facturée (DELETE refusé), la 2 ne l''est pas (DELETE propage).';

-- ------------------------------------------------------------
-- Grain : une ligne = un médicament dans une livraison
-- ON DELETE CASCADE : une ligne de livraison n'a pas de vie propre,
-- elle disparaît avec sa livraison.
-- ------------------------------------------------------------
CREATE TABLE delivery_lines (
    line_id       SERIAL  PRIMARY KEY,
    delivery_id   INTEGER NOT NULL,
    medication_id INTEGER NOT NULL,
    quantity      INTEGER NOT NULL,
    CONSTRAINT ligne_livraison_existe
        FOREIGN KEY (delivery_id) REFERENCES deliveries(delivery_id) ON DELETE CASCADE,
    CONSTRAINT ligne_medicament_existe
        FOREIGN KEY (medication_id) REFERENCES medications(medication_id),
    CONSTRAINT ligne_quantite_positive CHECK (quantity > 0)
);

COMMENT ON TABLE delivery_lines IS
  'Grain : un médicament livré. 5 lignes pour 3 livraisons -> fan-out. ON DELETE CASCADE.';

-- ------------------------------------------------------------
-- Grain : une ligne = une facture de livraison
-- ON DELETE RESTRICT : une facture est une pièce comptable, elle
-- INTERDIT de supprimer la livraison. C'est le refus que le projet
-- du chapitre 7 rencontre sur VeloCity.
-- ------------------------------------------------------------
CREATE TABLE delivery_invoices (
    invoice_id  SERIAL       PRIMARY KEY,
    delivery_id INTEGER      NOT NULL,
    amount      NUMERIC(10,2) NOT NULL,
    CONSTRAINT facture_livraison_existe
        FOREIGN KEY (delivery_id) REFERENCES deliveries(delivery_id) ON DELETE RESTRICT,
    CONSTRAINT facture_montant_positif CHECK (amount >= 0)
);

COMMENT ON TABLE  delivery_invoices        IS
  'Grain : une facture. 3 lignes, sur les livraisons 1 et 3. La livraison 2 n''en a aucune.';
COMMENT ON COLUMN delivery_invoices.amount IS
  'NUMERIC et jamais un flottant : c''est de l''argent (cf. activité 4969).';

-- ------------------------------------------------------------
-- Grain : une ligne = une note libre sur une livraison
-- ON DELETE SET NULL : la note garde une valeur documentaire même
-- sans sa livraison, on la détache au lieu de la détruire. D'où
-- delivery_id NULLABLE — sans quoi SET NULL serait indéclarable.
-- ------------------------------------------------------------
CREATE TABLE delivery_notes (
    note_id     SERIAL  PRIMARY KEY,
    delivery_id INTEGER,               -- nullable : condition de SET NULL
    note        TEXT    NOT NULL,
    CONSTRAINT note_livraison_existe
        FOREIGN KEY (delivery_id) REFERENCES deliveries(delivery_id) ON DELETE SET NULL
);

COMMENT ON TABLE delivery_notes IS
  'Grain : une note. 3 lignes, dont une déjà détachée. ON DELETE SET NULL.';

CREATE INDEX idx_catalog_supplier   ON supplier_catalog(supplier_id);
CREATE INDEX idx_lines_delivery     ON delivery_lines(delivery_id);
CREATE INDEX idx_lines_medication   ON delivery_lines(medication_id);
CREATE INDEX idx_invoices_delivery  ON delivery_invoices(delivery_id);
CREATE INDEX idx_notes_delivery     ON delivery_notes(delivery_id);
-- ============================================================
--  CareStock — données de référence
-- ============================================================

-- suppliers (3 lignes) — BioNordic ne livre rien : anti-jointure.
-- DEUX contact_email à NULL, et c'est le témoin : la contrainte
-- fournisseur_email_unique les accepte tous les deux.
INSERT INTO suppliers (supplier_id, supplier_name, country, contact_email) VALUES
  (1, 'PharmaDis',  'FR', 'commandes@pharmadis.example'),
  (2, 'MediSource', 'BE', NULL),
  (3, 'BioNordic',  'SE', NULL);

-- medications (6 lignes)
-- Paracétamol apparaît DEUX fois, sous deux formes : c'est le COUPLE
-- (nom, forme) qui est unique, pas le nom seul.
-- Les deux solutions ont dose_mg à NULL : le CHECK nu les a laissées passer.
INSERT INTO medications (medication_id, medication_name, form, dose_mg) VALUES
  (1, 'Paracétamol',         'comprimé', 500),
  (2, 'Paracétamol',         'sirop',    125),
  (3, 'Amoxicilline',        'comprimé', 250),
  (4, 'Ibuprofène',          'comprimé', 200),
  (5, 'Sérum physiologique', 'solution', NULL),
  (6, 'Vitamine D',          'solution', NULL);

-- supplier_catalog : VIDE, délibérément. C'est le bac à sable du 6.1.

-- deliveries (3 lignes) — la 2 n'est pas encore réceptionnée.
INSERT INTO deliveries (delivery_id, supplier_id, delivered_on, received_on) VALUES
  (1, 1, '2026-01-08', '2026-01-10'),
  (2, 2, '2026-01-12', NULL),
  (3, 1, '2026-01-15', '2026-01-16');

-- delivery_lines (5 lignes) — ON DELETE CASCADE
INSERT INTO delivery_lines (line_id, delivery_id, medication_id, quantity) VALUES
  (1, 1, 1, 200),
  (2, 1, 3,  50),
  (3, 2, 4, 120),
  (4, 2, 5, 300),
  (5, 3, 1, 150);

-- delivery_invoices (3 lignes) — ON DELETE RESTRICT. RIEN sur la livraison 2.
INSERT INTO delivery_invoices (invoice_id, delivery_id, amount) VALUES
  (1, 1, 1240.00),
  (2, 1,  320.50),
  (3, 3,  890.00);

-- delivery_notes (3 lignes) — ON DELETE SET NULL. La note 3 est déjà détachée.
INSERT INTO delivery_notes (note_id, delivery_id, note) VALUES
  (1, 1,    'Colis 2 endommagé à la réception, litige ouvert.'),
  (2, 2,    'Le transporteur signale une rupture de chaîne du froid.'),
  (3, NULL, 'Note conservée après archivage d''une livraison.');

-- Séquences : on aligne les compteurs sur les valeurs déjà insérées,
-- sinon un INSERT sans id échouerait en doublon de clé primaire.
-- supplier_catalog n'y figure pas : elle est vide et en IDENTITY.
DO $$
BEGIN
    PERFORM setval('suppliers_supplier_id_seq',         (SELECT MAX(supplier_id)   FROM suppliers));
    PERFORM setval('medications_medication_id_seq',     (SELECT MAX(medication_id) FROM medications));
    PERFORM setval('deliveries_delivery_id_seq',        (SELECT MAX(delivery_id)   FROM deliveries));
    PERFORM setval('delivery_lines_line_id_seq',        (SELECT MAX(line_id)       FROM delivery_lines));
    PERFORM setval('delivery_invoices_invoice_id_seq',  (SELECT MAX(invoice_id)    FROM delivery_invoices));
    PERFORM setval('delivery_notes_note_id_seq',        (SELECT MAX(note_id)       FROM delivery_notes));
END $$;
-- ============================================================
--  Contrôle de chargement : échoue bruyamment si l'état de
--  référence n'est pas celui que les pages du module 6 décrivent.
-- ============================================================
DO $$
DECLARE
    n_sup INTEGER; n_med INTEGER; n_cat INTEGER; n_del INTEGER;
    n_lin INTEGER; n_inv INTEGER; n_not INTEGER;
    n_dose_null INTEGER; n_mail_null INTEGER;
BEGIN
    SELECT COUNT(*) INTO n_sup FROM suppliers;
    SELECT COUNT(*) INTO n_med FROM medications;
    SELECT COUNT(*) INTO n_cat FROM supplier_catalog;
    SELECT COUNT(*) INTO n_del FROM deliveries;
    SELECT COUNT(*) INTO n_lin FROM delivery_lines;
    SELECT COUNT(*) INTO n_inv FROM delivery_invoices;
    SELECT COUNT(*) INTO n_not FROM delivery_notes;

    IF (n_sup, n_med, n_cat, n_del, n_lin, n_inv, n_not) <> (3, 6, 0, 3, 5, 3, 3) THEN
        RAISE EXCEPTION
          'Chargement CareStock incorrect : % fournisseurs / % médicaments / % catalogue / % livraisons / % lignes / % factures / % notes (attendu 3/6/0/3/5/3/3)',
          n_sup, n_med, n_cat, n_del, n_lin, n_inv, n_not;
    END IF;

    SELECT COUNT(*) INTO n_dose_null FROM medications WHERE dose_mg IS NULL;
    IF n_dose_null <> 2 THEN
        RAISE EXCEPTION 'Témoin « angle mort du CHECK » perdu : % dose_mg à NULL (attendu 2)', n_dose_null;
    END IF;

    SELECT COUNT(*) INTO n_mail_null FROM suppliers WHERE contact_email IS NULL;
    IF n_mail_null <> 2 THEN
        RAISE EXCEPTION 'Témoin « UNIQUE tolère plusieurs NULL » perdu : % contact_email à NULL (attendu 2)', n_mail_null;
    END IF;

    RAISE NOTICE '';
    RAISE NOTICE '  CareStock chargé : % fournisseurs, % médicaments, % livraisons, % lignes, % factures, % notes',
                 n_sup, n_med, n_del, n_lin, n_inv, n_not;
    RAISE NOTICE '  supplier_catalog est VIDE : c''est le bac à sable du chargement en masse (chapitre 6.1)';
    RAISE NOTICE '  Livraison 1 facturée -> DELETE refusé · livraison 2 non facturée -> DELETE propage CASCADE et SET NULL';
    RAISE NOTICE '  Angle mort du CHECK : % médicaments ont dose_mg à NULL malgré CHECK (dose_mg > 0)', n_dose_null;
    RAISE NOTICE '  UNIQUE et NULL : % fournisseurs sans contact_email, et ce n''''est pas un doublon', n_mail_null;
    RAISE NOTICE '';
END $$;
