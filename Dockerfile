FROM maven:3.8.8-eclipse-temurin-8 AS build

WORKDIR /workspace

COPY pom.xml .
RUN mvn -B -Dmaven.test.skip=true dependency:go-offline

COPY src ./src
RUN mvn -B -Dmaven.test.skip=true package

FROM eclipse-temurin:8-jre

WORKDIR /app

ENV TZ=Asia/Shanghai \
    SERVER_PORT=8081 \
    HMDP_UPLOAD_DIR=/app/uploads/imgs

RUN mkdir -p /app/uploads/imgs

COPY --from=build /workspace/target/*.jar /app/app.jar

EXPOSE 8081

ENTRYPOINT ["java", "-jar", "/app/app.jar"]
