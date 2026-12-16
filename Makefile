.PHONY: up verify availability down

up:
	bash scripts/cluster.sh up
	bash scripts/deploy-application.sh

verify:
	bash scripts/verify.sh

availability:
	bash scripts/availability-test.sh

down:
	bash scripts/cluster.sh down
