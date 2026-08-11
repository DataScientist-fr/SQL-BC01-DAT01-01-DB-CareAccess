# SQL BC01-DAT01 — un serveur, toutes les bases du cours

# Bases découvertes depuis sql/ : `make load` les traite toutes,
# `make load DB=fintrust` n'en traite qu'une.
DATABASES := $(notdir $(patsubst %/,%,$(wildcard sql/*/)))
DB ?= $(DATABASES)

.PHONY: up down load psql ls ui logs drop drop-all create reset

up:        ## Démarrer le serveur (crée et charge les bases au tout premier démarrage)
	docker compose up -d
	@echo "Attente du chargement..." && sleep 5
	@docker compose logs db 2>/dev/null | grep "chargé" || echo "  (relancer make logs dans quelques secondes)"

down:      ## Arrêter (les données sont conservées)
	docker compose down

load:      ## (Re)charger les données — toutes les bases, ou make load DB=fintrust
	@for db in $(DB); do \
		docker compose exec -T db psql -U $$db -d $$db \
			-v ON_ERROR_STOP=1 --quiet < sql/$$db/$$db.sql; \
		echo "  → sql/$$db/$$db.sql chargé"; \
	done

psql:      ## Console interactive — make psql DB=fintrust
	docker compose exec db psql -U $(firstword $(DB)) -d $(firstword $(DB))

ls:        ## Lister les bases du serveur et leur propriétaire
	@docker compose exec -T db psql -U admin -d postgres -tAF' · ' \
		-c "SELECT datname, pg_get_userbyid(datdba) FROM pg_database \
		    WHERE NOT datistemplate AND datname <> 'postgres' ORDER BY 1"

ui:        ## Adminer sur http://localhost:8081 (serveur db)
	docker compose --profile ui up -d
	@echo "  → http://localhost:8081"

logs:      ## Logs du serveur
	docker compose logs db

drop:      ## Supprimer une base et son rôle — make drop DB=fintrust
	@test "$(origin DB)" = "command line" \
		|| { echo "  Précisez la base : make drop DB=fintrust  (ou make drop-all)"; exit 1; }
	@test "$(FORCE)" = "1" || { printf "  Supprimer la base « %s » et son rôle ? [oui/N] " "$(DB)"; \
		read answer; test "$$answer" = "oui" || { echo "  annulé"; exit 1; }; }
	@for db in $(DB); do \
		docker compose exec -T db psql -U admin -d postgres -v ON_ERROR_STOP=1 --quiet \
			-c "DROP DATABASE IF EXISTS $$db WITH (FORCE);" \
			-c "DROP ROLE     IF EXISTS $$db;"; \
		echo "  → base et rôle $$db supprimés"; \
	done
	@echo "  (make create DB=… pour la recréer, make ls pour vérifier)"

drop-all:  ## Supprimer TOUTES les bases du cours et leurs rôles
	@test "$(FORCE)" = "1" || { printf "  Supprimer les %s bases (%s) et leurs rôles ? [oui/N] " \
		"$(words $(DATABASES))" "$(DATABASES)"; \
		read answer; test "$$answer" = "oui" || { echo "  annulé"; exit 1; }; }
	@$(MAKE) --no-print-directory drop DB="$(DATABASES)" FORCE=1

create:    ## Recréer une base supprimée : rôle + base + données — make create DB=fintrust
	@for db in $(DB); do \
		docker compose exec -T db psql -U admin -d postgres -v ON_ERROR_STOP=1 --quiet \
			-c "CREATE ROLE $$db LOGIN PASSWORD '$$db';" \
			-c "CREATE DATABASE $$db OWNER $$db;" \
			-c "REVOKE CONNECT ON DATABASE $$db FROM PUBLIC;" \
			-c "GRANT  CONNECT ON DATABASE $$db TO $$db;"; \
		docker compose exec -T db psql -U $$db -d $$db \
			-v ON_ERROR_STOP=1 --quiet < sql/$$db/$$db.sql; \
		echo "  → base $$db recréée et chargée"; \
	done

reset:     ## Repartir d'un cluster vierge — DÉTRUIT les données
	docker compose down -v
	$(MAKE) up
