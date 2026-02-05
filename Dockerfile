# Dockerfile для SIP Call Server с Erlang 20
FROM erlang:20-alpine

LABEL maintainer="sipcall@example.com"
LABEL version="1.0.0"
LABEL description="SIP Call Server with HTTP API"

WORKDIR /app

# Установим дополнительные утилиты
RUN apk add --no-cache curl

# Копируем исходный код
COPY src/ ./src/
COPY rebar.config ./

# Создаем ebin директорию
RUN mkdir -p ebin

# Компилируем
RUN erlc -o ebin src/*.erl

# Проверяем компиляцию
RUN ls -la ebin/*.beam && \
    echo "=== Compilation successful ===" && \
    erl -eval 'io:format("Erlang ~s~n", [erlang:system_info(otp_release)]), halt().' -noshell

# Открываем порты
EXPOSE 8888

# Запускаем приложение
CMD ["erl", "-pa", "ebin", "-noshell", "-eval", "sipcall_app:start(normal, []), timer:sleep(infinity)."]
