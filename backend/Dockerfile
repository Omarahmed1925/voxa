# syntax=docker/dockerfile:1

# ---- Build stage: same Maven/JDK image as local verify and CI ----
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app

# Resolve dependencies first so this layer is cached until pom.xml changes.
COPY pom.xml .
RUN mvn -B -q dependency:go-offline

COPY src ./src
# Tests run in CI and in the local `mvn -B verify`; the image build only packages.
RUN mvn -B -q package -DskipTests

# ---- Runtime stage: JRE only, non-root ----
FROM eclipse-temurin:21-jre
WORKDIR /app

RUN groupadd --system voxa \
    && useradd --system --gid voxa --no-create-home --shell /usr/sbin/nologin voxa \
    && mkdir -p /app/uploads \
    && chown voxa:voxa /app/uploads

COPY --from=build /app/target/voxa-backend-*.jar /app/app.jar

USER voxa
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
