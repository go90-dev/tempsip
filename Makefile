.PHONY: all compile run clean shell test help quick

ERL = erl
ERLC = erlc
REBAR3 = rebar3

all: compile

compile:
	@echo "=== Compiling SIP Call Server ==="
	@echo "Using Erlang OTP: $$($(ERL) -eval 'io:format("~s", [erlang:system_info(otp_release)]), halt().' -noshell)"
	@$(ERLC) -o ebin src/*.erl
	@echo "[✓] Compilation complete"
	@echo "Beam files in ebin/:"
	@ls -la ebin/*.beam 2>/dev/null || echo "No beam files yet"

run:
	@echo "=== Starting Server ==="
	@if [ -f "ebin/sipcall_app.beam" ]; then \
		echo "Server starting on port 8888..."; \
		echo "Test with: curl http://localhost:8888/"; \
		$(ERL) -pa ebin -noshell -eval "sipcall_app:start(normal, []), timer:sleep(infinity)."; \
	else \
		echo "[✗] Please compile first: make compile"; \
	fi

shell:
	@echo "=== Starting Erlang Shell ==="
	@$(ERL) -pa ebin

clean:
	@echo "=== Cleaning ==="
	@rm -rf ebin/*.beam _build
	@echo "[✓] Cleaned"

test:
	@echo "=== Testing API ==="
	@if [ -f "ebin/sipcall_app.beam" ]; then \
		echo "1. Starting test server..."; \
		$(ERL) -pa ebin -noshell -eval "sipcall_app:start(normal, []), timer:sleep(3000), halt()." & \
		SERVER_PID=$$!; \
		sleep 4; \
		echo "2. Testing endpoints:"; \
		echo "   Health:     $$(curl -s http://localhost:8888/health)"; \
		echo "   API call:   $$(curl -s http://localhost:8888/api/call/testuser)"; \
		echo "   Root:       $$(curl -s http://localhost:8888/ | head -1)"; \
		kill $$SERVER_PID 2>/dev/null; \
		wait $$SERVER_PID 2>/dev/null; \
		echo "3. Test complete"; \
	else \
		echo "[✗] Please compile first: make compile"; \
	fi

docker:
	@echo "=== Building Docker Image ==="
	@docker build -t sipcall:latest .
	@echo "[✓] Image built: sipcall:latest"
	@echo "Run with: docker run -p 8888:8888 sipcall:latest"

docker-run:
	@make docker
	@echo "=== Running in Docker ==="
	@docker run -p 8888:8888 sipcall:latest

quick:
	@make clean compile run

help:
	@echo "Available commands:"
	@echo "  make           - Compile project"
	@echo "  make run       - Run server"
	@echo "  make shell     - Start Erlang shell"
	@echo "  make clean     - Clean build files"
	@echo "  make test      - Test API endpoints"
	@echo "  make docker    - Build Docker image"
	@echo "  make docker-run - Build and run in Docker"
	@echo "  make quick     - Clean, compile and run"
	@echo ""
	@echo "Current Erlang: $$($(ERL) -eval 'io:format("OTP ~s", [erlang:system_info(otp_release)]), halt().' -noshell)"
