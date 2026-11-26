# Calculadora de Tributos – Regime Regular (github.com/ReceitaFederal/calculadora-rtc-regime-regular), perfil offline.
# Copiar para a raiz do fork como "Dockerfile". O banco SQLite é gerado no build (flyway:migrate) e fica na imagem, somente
# leitura. Sem autenticação: só na rede interna (rede Docker "core", sem porta publicada).
#
# Upstream 1.7.2: Java 25 e Spring Boot 4.1 (não 21/3.5); API em :8080/api (aqui 8083) e actuator em :9101/health.

# Maven da imagem oficial em vez do mvnw: o wrapper baixa o próprio jar (que não está no git) e quebra com CRLF.
FROM maven:3.9-eclipse-temurin-25 AS build
WORKDIR /src

# Dependências primeiro: sem mudança no pom.xml, a camada vem do cache.
COPY pom.xml lombok.config ./
RUN mvn -B -q dependency:go-offline

# Banco da calculadora (./calculadora/db/calculadora-pro.db), gerado a partir dos scripts versionados do upstream.
COPY flyway flyway
RUN mkdir -p calculadora/db && mvn -B flyway:migrate -Dflyway.configFiles=./flyway/flyway-pro.conf --errors

COPY src src
RUN mvn -B -DskipTests package

FROM eclipse-temurin:25-jre-alpine

RUN apk add --no-cache tzdata \
    && addgroup -S rtc && adduser -S -G rtc rtc

ENV TZ=America/Sao_Paulo \
    SPRING_PROFILES_ACTIVE=offline \
    SERVER_PORT=8083 \
    JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=75 -XX:+ExitOnOutOfMemoryError"

WORKDIR /app

COPY --from=build /src/target/api-regime-geral.jar app.jar
# O perfil offline abre ./calculadora/db/calculadora-pro.db (relativo ao WORKDIR) com mode=ro: o arquivo fica do root.
COPY --from=build /src/calculadora/db/calculadora-pro.db calculadora/db/calculadora-pro.db

USER rtc

EXPOSE 8083

HEALTHCHECK --interval=30s --timeout=5s --start-period=90s --retries=3 \
    CMD wget -qO- http://127.0.0.1:9101/health || exit 1

ENTRYPOINT ["java", "-jar", "/app/app.jar"]
