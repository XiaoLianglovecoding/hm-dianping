# AGENTS: How to be productive in this codebase

This file collects the minimal, actionable knowledge an AI coding agent needs to edit, run and extend this Spring Boot project quickly.

1) Big-picture
- Spring Boot monolith (Java 8) using MyBatis-Plus for DB access, Redis for caching/coordination, Redisson for distributed locks.
- Key packages: `com.hmdp.controller` (HTTP layer), `com.hmdp.service` (business logic), `com.hmdp.mapper` (MyBatis mappers), `com.hmdp.utils` (redis helpers, locks, token handling), `src/main/resources` (config + Lua scripts).

2) Important integration points & patterns
- Redis: used heavily for caching, locks, streams and Lua scripts. Constants are in `com.hmdp.utils.RedisConstants` (e.g. `LOGIN_USER_KEY`, `CACHE_SHOP_KEY`, `SECKILL_STOCK_KEY`).
- Caching helpers: `com.hmdp.utils.CacheClient` implements three patterns used across code: cache-through (pass-through), mutex lock, and logical-expire + async rebuild.
- Authentication: token is read from HTTP header `authorization` by `RefreshTokenInterceptor` (registered in `MvcConfig`); token -> Redis hash stored under `login:token:{token}` and TTL is refreshed in that interceptor. `LoginInterceptor` enforces presence of `UserHolder.getUser()`.
- Seckill (flash sale): business logic loads a Lua script via a ClassPathResource and executes it with `StringRedisTemplate.execute`. The file lives in `src/main/resources` (look for `seckill`/`SECKILL_SCRIPT.lua`); results are Long codes indicating status. Asynchronous order processing uses Redis Streams (commented variants) or a blocking queue; unique IDs come from `RedisIdWorker`.
- Distributed locking / fallbacks: Redisson is configured in `RedissonConfig`; some flows use Redisson locks (e.g. in `VoucherOrderServiceImpl`) and some use a custom `SimpleRedisLock`/`ILock`.
- Transaction boundary: `createVoucherOrder(...)` is `@Transactional`. When it must be invoked from another thread the code obtains a proxy via `AopContext.currentProxy()` — search for this pattern before changing transactional behavior.

3) Project-specific conventions
- ThreadLocal user context: `UserHolder` stores `UserDTO` per-request. Always clear in `afterCompletion()` (interceptors do this).
- Token header name is exactly `authorization` (lowercase used in code). Modify both client and server code accordingly.
- Redis key prefixes are centralized in `RedisConstants` — reuse them.
- Cache JSON (de)serialization uses Hutool `JSONUtil` and `RedisData` wrapper for logical expiration.
- Lua scripts are loaded from classpath via `ClassPathResource("seckill.lua")`. Verify actual filename (resources contain `SECKILL_SCRIPT.lua`) — agents should search resources for exact names before editing code or adding scripts.

4) Build / run / test workflows
- Build locally: `mvn -DskipTests package` or `mvn clean package` (Java 8, Spring Boot maven plugin in `pom.xml`).
- Run from source: `mvn spring-boot:run` or run the generated jar: `java -jar target/*.jar`.
- Run full stack with Docker: `docker-compose up --build` (see `docker-compose.yml`). The compose file brings up MySQL (mapped host port 3307), Redis (6379) and the app (8081). Use env vars in `docker-compose.yml` to wire services.
- Tests: `mvn test`.

5) Files to inspect first when making changes
- `src/main/java/com/hmdp/config/*` — app wiring: interceptors, MyBatis, Redisson.
- `src/main/java/com/hmdp/utils/*` — caching, locking, token handling, Redis keyspace: most infra patterns live here.
- `src/main/java/com/hmdp/service/impl/VoucherOrderServiceImpl.java` — complex example: Lua scripts, Redis Streams, async processing, Redisson locks, AOP proxy usage and transactional order creation.
- `src/main/resources` — `application.yaml` (env var placeholders), SQL initializer `db/hmdp.sql`, Lua scripts (`SECKILL_SCRIPT.lua`, `unlock.lua`, `yibumiaosha.lua`).

6) Quick-edit checklist for safe changes
- If touching a Redis key, update `RedisConstants` and search code for usages (don’t change string literals in multiple places).
- When adding a Lua script: put it under `src/main/resources` and ensure the code uses the exact filename passed to `ClassPathResource`.
- If you need transactional behavior invoked from another thread, preserve the `AopContext.currentProxy()` pattern or move the logic to a separate @Service bean so calling the bean from another thread uses appropriate proxy semantics.
- When modifying auth/token behavior, update `RefreshTokenInterceptor` and `MvcConfig` interceptor order — `RefreshTokenInterceptor` is registered with order 0 (runs before the `LoginInterceptor` order 1).

7) Troubleshooting tips
- If Redis script cannot be found at runtime, check classpath filename casing (`seckill.lua` vs `SECKILL_SCRIPT.lua`) and re-package.
- When debugging order/transaction issues: check `VoucherOrderServiceImpl` for where proxy is obtained and whether the thread handing and Redis stream code paths are enabled (several implementations are commented out).
- To reproduce DB state locally quickly: `docker-compose up` initializes DB from `src/main/resources/db/hmdp.sql`.

If you want, I can now (1) run a quick grep of potential filename mismatches for Lua scripts and report findings.

