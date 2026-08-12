-- ============================================================
--  VeloCity — base de TRAVAIL du projet du chapitre 3.4
--  Cours SQL BC01-DAT01-01
-- ============================================================
--
--  CETTE BASE EST VIDE, ET C'EST VOULU.
--
--  Les autres bases du serveur (careaccess, fintrust) sont livrées
--  chargées : l'apprenant les interroge. Celle-ci est l'inverse —
--  elle est vide parce que le schéma EST le livrable du projet 3.4.
--  L'apprenant part d'un cahier des charges en prose et conçoit
--  lui-même les tables, les clés et les contraintes.
--
--  Rôle de ce fichier : donner à l'apprenant une base dont il est
--  PROPRIÉTAIRE, donc où il a le droit de créer, modifier et
--  supprimer des tables — ce qu'il ne peut pas faire dans les bases
--  de démonstration.
--
--  `make load DB=velocity` remet la base à blanc, quelles que soient
--  les tables créées entre-temps : c'est le bouton « je repars de
--  zéro » du projet. Le DROP SCHEMA est donc délibéré, pas un
--  copier-coller des autres fichiers.
--
--  Depuis PostgreSQL 15, le schéma public appartient au propriétaire
--  de la base. Ce fichier étant joué EN TANT QUE velocity (cf.
--  init/10-databases.sh), le DROP puis CREATE SCHEMA lui rendent un
--  schéma dont il est propriétaire, avec le droit d'y créer.
-- ============================================================

DROP SCHEMA IF EXISTS public CASCADE;
CREATE SCHEMA public;

-- ------------------------------------------------------------
-- Contrôle de chargement. Les autres bases vérifient leurs
-- volumes ; ici on vérifie l'inverse : que la base est bien vide.
-- ------------------------------------------------------------
DO $$
DECLARE
    n_tables INTEGER;
BEGIN
    SELECT COUNT(*) INTO n_tables
    FROM information_schema.tables
    WHERE table_schema = 'public' AND table_type = 'BASE TABLE';

    IF n_tables <> 0 THEN
        RAISE EXCEPTION
          'VeloCity devrait être vide après chargement, % table(s) trouvée(s)', n_tables;
    END IF;

    RAISE NOTICE '';
    RAISE NOTICE '  VeloCity prêt : base vide, 0 table — c''est normal.';
    RAISE NOTICE '  Le schéma est le livrable du projet du chapitre 3.4 : à vous de le créer.';
    RAISE NOTICE '';
END $$;
