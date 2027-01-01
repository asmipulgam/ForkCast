# Loads .env if there is one and passes it to every command below.
-include .env
export

.PHONY: up down migrate migrate-down seed generate run test

up:
	docker compose up -d --wait

down:
	docker compose down

migrate:
	goose -dir migrations postgres "$(DATABASE_URL)" up

migrate-down:
	goose -dir migrations postgres "$(DATABASE_URL)" down

seed:
	cat seed/seed.sql seed/dining_hours.sql | docker compose exec -T postgres psql -U forkcast -d forkcast -v ON_ERROR_STOP=1

generate:
	sqlc generate

run:
	go run ./cmd/api

test:
	go vet ./...
	go test -race ./...
	go run golang.org/x/vuln/cmd/govulncheck@latest ./...