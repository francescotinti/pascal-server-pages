# Confronto con altri framework web

Dove sta Pascal Server Pages rispetto a sei framework diffusi, sugli stessi dieci punti. È un riferimento da
riaprire quando si decide che cosa fare dopo: non una classifica.

**Come è stato fatto.** I dati sugli altri framework vengono da una ricerca del 2026-12-25 sulle loro pagine
ufficiali (elenco in fondo a ogni punto). Non sono stati ricontrollati uno per uno da una seconda lettura:
prima di citarne uno fuori da qui lo si rilegge alla fonte. La riga di Pascal Server Pages viene dal codice
e da `doc/TECNICO.md` alla stessa data.

**Segni.** ✓ letto sulla pagina indicata · ~ non letto direttamente (riassunto di una ricerca o conoscenza
generale): vale come non verificato. (a) dentro il framework · (b) pacchetto ufficiale a parte · (c) solo
pacchetti di terzi · (d) non c'è.

## Versioni confrontate

| Framework | Versione | Data | Fonte |
|---|---|---|---|
| Pascal Server Pages | ramo `main`, dopo la tappa C4 della cache HTTP | 2026-12-25 | questo repository |
| Spring Boot | 4.2.1 (4.2.0 il 2026-11-19) | 2026-12-18 | ✓ https://api.github.com/repos/spring-projects/spring-boot/releases |
| Ruby on Rails | 8.1.4.1 (8.1.0 il 2025-10-22 ~; la 8.2 non è uscita ~) | 2026-11-04 | ✓ https://rubygems.org/api/v1/gems/rails.json |
| Django | 6.1.4 (6.1 il 2026-08-05) | 2026-12-02 | ✓ https://www.djangoproject.com/download/ |
| Laravel | 13.49.0 (Laravel 13 il 2026-03-17, PHP 8.3–8.6) | 2026-12-22 | ✓ https://laravel.com/docs/13.x/releases |
| ASP.NET Core | 11.0.1 (.NET 11, uscita il 2026-11-10; .NET 10 è la LTS) | 2026-12-08 | ✓ https://dotnet.microsoft.com/en-us/platform/support/policy/dotnet-core |
| Phoenix | 1.8.19 (1.8.0 il 2025-08-05), LiveView 1.2.18 | 2026-12-14 | ✓ https://hex.pm/api/packages/phoenix |

## 1. HTTP di base

| | File statici: copia già avuta | Risposte dinamiche: copia già avuta | Compressione | Parte di un file (`Range`) |
|---|---|---|---|---|
| **Pascal Server Pages** | (a) `ETag`, `Last-Modified`, 304, anche per `SendFile` | (a) `NotModified` nei controller, `<etag>` nel file del sito | (a) `--compress`: gzip, spenta se non la si chiede (di solito la fa nginx davanti) | (d) |
| Spring Boot | (a) `Last-Modified` ✓; file già compressi gzip/br (`EncodedResourceResolver`) ✓ | (a) `ResponseEntity….eTag()`, `checkNotModified`, `ShallowEtagHeaderFilter` ✓ | (a) `server.compression.enabled` ✓ (quali algoritmi: non detto) | (a) per `Resource` e file statici ✓ |
| Rails | (a) `ActionDispatch::Static` ~; in produzione (b) Thruster ✓ | (a) `Rack::ETag` e `Rack::ConditionalGet` già accesi; `fresh_when`, `stale?` ✓ | (b) Thruster, solo gzip ✓ | ~ |
| Django | (d) non serve file in produzione ✓ (WhiteNoise, di terzi ~) | (a) decoratori `condition`, `etag`, `last_modified`; `ConditionalGetMiddleware` ✓ | (a) `GZipMiddleware`, solo gzip ✓ | (d) ✓ |
| Laravel | (d) lasciato al server web ✓ | (a) middleware `cache.headers` con `etag` ✓ (se risponda 304 da sé ~) | (d); (b) con Octane e FrankenPHP: Brotli e Zstandard ✓ | ~ |
| ASP.NET Core | (a) `MapStaticAssets`: gzip e Brotli alla build, impronta, `ETag`, `Last-Modified` ✓ | (a) cache dell'uscita con `ETag` e 304 ✓; nulla di automatico | (a) Brotli, Gzip, Zstandard (predefinito in .NET 11) ✓; spenta sotto HTTPS se non la si chiede ✓ | (a) `enableRangeProcessing` ✓ |
| Phoenix | (a) `Plug.Static`: `ETag` da dimensione e data; serve `.gz` e `.br` ✓ | (d) ~ | (a) Bandit: accesa, zstd, gzip, deflate ✓ | (d) ✓ (a mano con `send_file`) |

Fonti: ✓ https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-caching.html · ✓ https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-config/static-resources.html · ✓ https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-range.html · ✓ https://docs.spring.io/spring-boot/how-to/webserver.html · ✓ https://guides.rubyonrails.org/rails_on_rack.html · ✓ https://guides.rubyonrails.org/caching_with_rails.html · ✓ https://github.com/basecamp/thruster · ✓ https://docs.djangoproject.com/en/6.1/topics/conditional-view-processing/ · ✓ https://docs.djangoproject.com/en/6.1/ref/middleware/ · ✓ https://docs.djangoproject.com/en/6.1/howto/static-files/deployment/ · ✓ https://laravel.com/docs/13.x/responses · ✓ https://laravel.com/docs/13.x/octane · ✓ https://learn.microsoft.com/en-us/aspnet/core/fundamentals/static-files?view=aspnetcore-11.0 · ✓ https://learn.microsoft.com/en-us/aspnet/core/performance/response-compression?view=aspnetcore-11.0 · ✓ https://learn.microsoft.com/en-us/aspnet/core/performance/caching/output?view=aspnetcore-11.0 · ✓ https://plug.hexdocs.pm/Plug.Static.html · ✓ https://bandit.hexdocs.pm/Bandit.html

## 2. Aggiornamenti dal vivo

| | WebSocket | Eventi dal server (SSE) | Risposta a pezzi | Interfaccia guidata dal server |
|---|---|---|---|---|
| **Pascal Server Pages** | (d) | (d) | (d) la pagina arriva tutta insieme (`Response.Flush` non c'è) | (d) |
| Spring Boot | (a) WebSocket, STOMP, SockJS ✓ | (a) `SseEmitter` ✓ | (a) `ResponseBodyEmitter` ✓ | (a) solo lato server: frammenti per htmx e Turbo ✓ |
| Rails | (a) Action Cable (Solid Cable, Redis, PostgreSQL) ✓ | (a) `ActionController::Live` ✓ | (a) ✓ | (b) Hotwire (Turbo, Stimulus) ✓ |
| Django | (b) Channels con Daphne ✓ | (d) a mano con `StreamingHttpResponse` ✓ | (a) `StreamingHttpResponse` ✓ | (a) parti di modello `partialdef` dalla 6.0 ✓; htmx di terzi ~ |
| Laravel | (b) Broadcasting con Reverb ✓ | (a) «Event Streams» ✓ | (a) `response()->stream()` ✓ | (b) Livewire ✓ |
| ASP.NET Core | (a) SignalR; WebSocket grezzi ✓ | (a) `TypedResults.ServerSentEvents` (da .NET 10) ✓ | (a) ✓ | (a) Blazor ✓ |
| Phoenix | (a) Channels, PubSub ✓ | (d) a mano con `chunk` ✓ | (a) `Plug.Conn.chunk` ✓ | (b, già incluso) LiveView 1.2 ✓ |

Fonti: ✓ https://docs.spring.io/spring-framework/reference/web/websocket.html · ✓ https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-ann-async.html · ✓ https://docs.spring.io/spring-framework/reference/web/webmvc-view/mvc-fragments.html · ✓ https://guides.rubyonrails.org/action_cable_overview.html · ✓ https://hotwired.dev/ · ✓ https://channels.readthedocs.io/en/latest/ · ✓ https://docs.djangoproject.com/en/6.1/releases/6.0/ · ✓ https://laravel.com/docs/13.x/broadcasting · ✓ https://laravel.com/docs/13.x/starter-kits · ✓ https://learn.microsoft.com/en-us/aspnet/core/signalr/introduction?view=aspnetcore-11.0 · ✓ https://learn.microsoft.com/en-us/aspnet/core/blazor/?view=aspnetcore-11.0 · ✓ https://phoenix.hexdocs.pm/channels.html · ✓ https://plug.hexdocs.pm/Plug.Conn.html

## 3. Lingue

| | Cataloghi dei testi | Scelta della lingua dalla richiesta | Plurali | Date e numeri |
|---|---|---|---|---|
| **Pascal Server Pages** | (d) testi in italiano; il sito può sostituire quelli dei rifiuti (`<message>`) | (d) | (d) | (a) una forma per sito (`<formats>`), non per lingua |
| Spring Boot | (a) `messages.properties` ✓ | (a) `Accept-Language`, cookie, sessione ✓ | ~ (del JDK) | ~ (del JDK) |
| Rails | (a) YAML in `config/locales` ✓ | a mano (`params[:locale]`) ✓ | (a) inglese; le altre lingue con rails-i18n (c) ✓ | (a) `localize`, `number_to_currency` ✓ |
| Django | (a) gettext, `makemessages` ✓ | (a) `LocaleMiddleware` ✓ | (a) `ngettext` ✓ | (a) formati per lingua ✓ |
| Laravel | (a) file in `lang/` ✓ | (d) a mano (`App::setLocale`) ✓ | (a) `trans_choice` ✓ | (a) `Number::format` ✓; date con Carbon ~ |
| ASP.NET Core | (a) `IStringLocalizer` ✓ | (a) `RequestLocalizationMiddleware` ✓ | (d) ✓ | (a) `CultureInfo` ✓ |
| Phoenix | (b, già incluso) Gettext ✓ | (d) a mano ✓ | (a) `ngettext` ✓ | (d) ✓; ex_cldr di terzi ~ |

Fonti: ✓ https://docs.spring.io/spring-boot/reference/features/internationalization.html · ✓ https://guides.rubyonrails.org/i18n.html · ✓ https://docs.djangoproject.com/en/6.1/topics/i18n/translation/ · ✓ https://docs.djangoproject.com/en/6.1/topics/i18n/formatting/ · ✓ https://laravel.com/docs/13.x/localization · ✓ https://learn.microsoft.com/en-us/aspnet/core/fundamentals/localization/select-language-culture?view=aspnetcore-11.0 · ✓ https://gettext.hexdocs.pm/Gettext.html

## 4. Identità

| | Impronta delle parole d'ordine (predefinita) | Passkey | Codici a tempo (TOTP) | «Ricordami» | Cliente OAuth2 / OpenID Connect | Sessioni aperte: elenco e revoca |
|---|---|---|---|---|---|---|
| **Pascal Server Pages** | PBKDF2-HMAC-SHA1, 600 000 giri (`authdb`); Argon2id in piano | (d) in piano | (a) con codici di riserva e codice QR | (d) | (a) OpenID Connect, solo RS256 | (d); i token delle API si elencano e si revocano |
| Spring (Spring Security, b) | bcrypt ✓; Argon2, scrypt, PBKDF2 a scelta ✓ | (b) `spring-security-webauthn` ✓ | (d) ✓ | (b) ✓ | (b) `oauth2Login()` ✓ | (b) controllo delle sessioni; Spring Session ✓; senza pagine |
| Rails | bcrypt (`has_secure_password`; generatore dalla 8.0) ✓ | (d) ✓ | (d) ~ | ~ | (d) ~ (OmniAuth) | il generatore crea la tabella delle sessioni ✓; senza pagine |
| Django | PBKDF2-SHA256, 1 500 000 giri nella 6.1 ✓; Argon2 a scelta ✓ | (d) ✓ | (d) ✓ | (d) ✓ | (d) ✓ (django-allauth ~) | no ✓; cambiare parola chiude tutte le sessioni ✓ |
| Laravel | bcrypt ✓; `argon2id` a scelta ✓ | (b) Fortify, `laravel/passkeys` ✓ | (b) Fortify, con codici di riserva ✓ | (a) ✓ | (b) Socialite ✓ | (a) `logoutOtherDevices` ✓; elenco no ✓ |
| ASP.NET Core (Identity, a) | PBKDF2, 100 000 giri ✓ (quale HMAC ~) | (a) da .NET 10 ✓ | (a) ✓ | (a) ✓ | (a/b) Google, Facebook, Microsoft; OpenID Connect ✓ | (d) ~ |
| Phoenix (`phx.gen.auth`, a) | bcrypt (pbkdf2 su Windows); Argon2 consigliato dai documenti ✓ | (d) ✓ | (d) ✓ | ~ | (d) ✓ | sessioni e token in una tabella ✓; senza pagine |

Fonti: ✓ https://docs.spring.io/spring-security/reference/features/authentication/password-storage.html · ✓ https://docs.spring.io/spring-security/reference/servlet/authentication/passkeys.html · ✓ https://docs.spring.io/spring-security/reference/servlet/authentication/mfa.html · ✓ https://guides.rubyonrails.org/security.html · ✓ https://guides.rubyonrails.org/8_1_release_notes.html · ✓ https://docs.djangoproject.com/en/6.1/topics/auth/passwords/ · ✓ https://docs.djangoproject.com/en/6.1/releases/6.1/ · ✓ https://laravel.com/docs/13.x/hashing · ✓ https://laravel.com/docs/13.x/fortify · ✓ https://laravel.com/docs/13.x/socialite · ✓ https://learn.microsoft.com/en-us/aspnet/core/security/authentication/identity-configuration?view=aspnetcore-11.0 · ✓ https://learn.microsoft.com/en-us/aspnet/core/security/authentication/passkeys/?view=aspnetcore-11.0 · ✓ https://learn.microsoft.com/en-us/aspnet/core/security/authentication/mfa?view=aspnetcore-11.0 · ✓ https://phoenix.hexdocs.pm/mix_phx_gen_auth.html

## 5. API

| | Documento OpenAPI | Versioni | Limite alle richieste | Limite condiviso fra più programmi |
|---|---|---|---|---|
| **Pascal Server Pages** | (d) in piano | (d) | (a) `Server.RateLimit`, limiti degli accessi e dei token | no: è in memoria, per programma |
| Spring Boot | (c) springdoc-openapi ✓ | (a) da Boot 4 (`ApiVersionResolver`) ✓ | (d) ~; (b) solo nel gateway ✓ | nel gateway, con Redis ✓ |
| Rails | (d) ~ | (d) ~ | (a) `rate_limit` ✓ | sì, se la cache è condivisa (Redis) ✓ |
| Django | (d) ~ | (d) ~ | (d) ~ | ~ |
| Laravel | (d) ✓ | (d) ✓ | (a) `RateLimiter::for` ✓ | sì, con la cache su Redis ✓ |
| ASP.NET Core | (b) `Microsoft.AspNetCore.OpenApi`, OpenAPI 3.2 ✓ | (c) Asp.Versioning ✓ | (a) middleware `RateLimiting` ✓ | non detto nella pagina ✓ |
| Phoenix | (d) ✓ | (d) ✓ | (d) ✓; Hammer di terzi ✓ | Hammer: Redis o Mnesia ✓ |

Fonti: ✓ https://springdoc.org/ · ✓ https://docs.spring.io/spring-framework/reference/web/webmvc-versioning.html · ✓ https://api.rubyonrails.org/classes/ActionController/RateLimiting/ClassMethods.html · ✓ https://laravel.com/docs/13.x/rate-limiting · ✓ https://learn.microsoft.com/en-us/aspnet/core/fundamentals/openapi/overview?view=aspnetcore-11.0 · ✓ https://learn.microsoft.com/en-us/aspnet/core/performance/rate-limit?view=aspnetcore-11.0 · ✓ https://phoenix.hexdocs.pm/json_and_apis.html · ✓ https://hammer.hexdocs.pm/readme.html

## 6. Osservabilità

| | Stato di salute | Misure (Prometheus) | Tracce (OpenTelemetry) | Registri strutturati |
|---|---|---|---|---|
| **Pascal Server Pages** | (a) `/live`, `/ready` su una porta a parte, controlli del sito | (a) `/metrics` nel formato di Prometheus | (d); c'è solo `X-Request-Id` in ogni risposta e riga | (a) JSON, contesto, appender di rete e di base (`logkit`) |
| Spring Boot | (a, Actuator) ✓ | (a) Micrometer ✓ | (a) Micrometer Tracing, starter OpenTelemetry dalla 4.0 ✓ | (a) ecs, gelf, logstash ✓ |
| Rails | (a) `/up` ✓ | (d) ~ | (d) ~ | (a) `Rails.event` dalla 8.1 ✓ |
| Django | (d) ~ | (d) ~ | (d) ~ | `logging` di Python; JSON non detto ✓ |
| Laravel | (a) `/up` ✓ | (b) Pulse ~ | Nightwatch ✓; OpenTelemetry di terzi ~ | (a) Monolog, contesto ✓ |
| ASP.NET Core | (a) ✓ | (a) misure dentro, Prometheus attraverso OpenTelemetry ✓ | (a) attributi nativi in .NET 11 ✓ | (a) `ILogger` ✓ |
| Phoenix | (d) ✓ | (a) Telemetry ✓; verso Prometheus di terzi ~ | (d) ~ | (a) Logger con metadati ✓ |

Fonti: ✓ https://docs.spring.io/spring-boot/reference/actuator/endpoints.html · ✓ https://docs.spring.io/spring-boot/reference/actuator/tracing.html · ✓ https://docs.spring.io/spring-boot/reference/features/logging.html · ✓ https://guides.rubyonrails.org/8_1_release_notes.html · ✓ https://docs.djangoproject.com/en/6.1/topics/logging/ · ✓ https://laravel.com/docs/13.x/logging · ✓ https://learn.microsoft.com/en-us/aspnet/core/host-and-deploy/health-checks?view=aspnetcore-11.0 · ✓ https://learn.microsoft.com/en-us/dotnet/core/diagnostics/observability-with-otel · ✓ https://phoenix.hexdocs.pm/telemetry.html

## 7. File e risorse

| | File caricati su un deposito esterno (S3…) | Varianti delle immagini | Impronta nei nomi di stile e script |
|---|---|---|---|
| **Pascal Server Pages** | (d) solo una cartella del disco (`--uploads`) | (a) ridurre e ritagliare (libgd, TurboJPEG) | (a) `Server.Asset`: la versione (dimensione e data) nell'indirizzo |
| Spring Boot | (d) ~ | (d) ~ | (a) `VersionResourceResolver` ✓ |
| Rails | (a) Active Storage: disco, S3, GCS ✓ | (a) libvips o ImageMagick ✓ | (b, già incluso) Propshaft ✓ |
| Django | (a) solo l'astrazione, col disco ✓; S3 di terzi ~ | (d) ~ | (a) `ManifestStaticFilesStorage` ✓ |
| Laravel | (a) Filesystem: locale, S3, SFTP ✓ | (a, con `intervention/image`) ✓ | (b) plugin di Vite ✓ |
| ASP.NET Core | (d) ✓ | (d) ~ | (a) `MapStaticAssets` ✓ |
| Phoenix | ~ | (d) ~ | (a) `mix phx.digest` ✓ |

Fonti: ✓ https://guides.rubyonrails.org/active_storage_overview.html · ✓ https://guides.rubyonrails.org/asset_pipeline.html · ✓ https://docs.djangoproject.com/en/6.1/ref/contrib/staticfiles/ · ✓ https://laravel.com/docs/13.x/filesystem · ✓ https://laravel.com/docs/13.x/vite · ✓ https://learn.microsoft.com/en-us/aspnet/core/mvc/models/file-uploads?view=aspnetcore-11.0 · ✓ https://phoenix.hexdocs.pm/Mix.Tasks.Phx.Digest.html

## 8. Dati

| | ORM | Migrazioni | Basi di dati | Lavori in coda | Lavori a orario | Cache |
|---|---|---|---|---|---|---|
| **Pascal Server Pages** | (a) in parte: un DAO generico (`psporm`, 2026-12-26) per chiave, per esempio, a pagine, con associazioni caricate su richiesta, proprietà conservate ma non mostrate, mappatura in XML alla maniera di hbm, e una sessione per richiesta (stesso oggetto per la stessa riga, scrittura delle sole colonne cambiate, cascata); criteri, ordine e lettura attraverso un legame (`Fetch`), «o», conti e somme (libreria `pasbernate`), versioni, molti a molti, legami caricati quando servono (`Need`), un linguaggio di query alla HQL (`CreateQuery`, query con un nome; sottoquery, `case` e funzioni, `union`, `intersect` ed `except`, `update` e `delete` in blocco; senza `insert`, tabelle derivate e finestre) eseguito anche da una sessione che fa da porta per ogni classe; proprietà calcolate dalla base (`Formula`) e filtro fisso sulla classe (`Where`); le istruzioni `create table` dalle classi (con lunghezze, `not null`, `unique` e chiavi esterne, se dichiarati), il confronto fra classi e base all'avvio e la bozza di ciò che manca (`--schema`: scritta, non applicata); senza caricamento pigro trasparente: il resto è SQL nei DAO | (a) file SQL numerati e passi compilati (`migrationsdb`) | SQLite, PostgreSQL, MySQL e MariaDB (`basedb`) | (a) coda nella base, tentativi con attesa crescente | (a) `every` e `at`, uno solo fra più programmi | (d) solo `Application`, in memoria |
| Spring Boot | (b) Spring Data JPA, JDBC ~ | (c, già collegati) Flyway, Liquibase ✓ | ogni JDBC ~ | (d) ✓ | (a) `@EnableScheduling`; Quartz ✓ | (a) astrazione con più depositi ✓ |
| Rails | (a) Active Record | (a) | MySQL, MariaDB, PostgreSQL, SQLite ✓ | (a) Active Job, Solid Queue ✓ | (a) `config/recurring.yml` ✓ | Solid Cache, Redis, Memcached ✓ |
| Django | (a) | (a) | PostgreSQL, MariaDB, MySQL, Oracle, SQLite ✓ | (a) Tasks dalla 6.0, ma senza chi li esegue ✓ | (d) ✓ | Memcached, Redis, base, file ✓ |
| Laravel | (a) Eloquent | (a) | MariaDB, MySQL, PostgreSQL, SQLite, SQL Server ✓ | (a) base, Redis, SQS ✓ | (a) `schedule:run`, `onOneServer` ✓ | base, Redis, Memcached, file ✓ |
| ASP.NET Core | (b) EF Core | (b) ✓ | SQL Server, SQLite, Cosmos; PostgreSQL di Npgsql ✓ | (d) solo in memoria ✓ | (d) ~ | `IMemoryCache`, `IDistributedCache`, `HybridCache` ✓ |
| Phoenix | (b, già incluso) Ecto ✓ | (b) ✓ | PostgreSQL, MySQL, SQL Server, SQLite ✓ | (d); Oban di terzi ✓ | Oban ✓ | (d) ~ |

Fonti: ✓ https://docs.spring.io/spring-boot/reference/features/task-execution-and-scheduling.html · ✓ https://docs.spring.io/spring-boot/reference/io/caching.html · ✓ https://guides.rubyonrails.org/active_job_basics.html · ✓ https://docs.djangoproject.com/en/6.1/ref/databases/ · ✓ https://docs.djangoproject.com/en/6.1/topics/tasks/ · ✓ https://laravel.com/docs/13.x/queues · ✓ https://laravel.com/docs/13.x/scheduling · ✓ https://learn.microsoft.com/en-us/ef/core/providers/ · ✓ https://learn.microsoft.com/en-us/aspnet/core/fundamentals/host/hosted-services?view=aspnetcore-11.0 · ✓ https://ecto.hexdocs.pm/Ecto.html · ✓ https://oban.hexdocs.pm/Oban.html

## 9. Distribuzione

| | Piattaforme | Container | Un solo programma | HTTP/2 | HTTP/3 |
|---|---|---|---|---|---|
| **Pascal Server Pages** | solo Linux x86-64 | (d) c'è il servizio di systemd e l'esempio di nginx | (a) il sito compilato è un eseguibile | (d) HTTP/1.1; il resto lo fa nginx davanti | (d) |
| Spring Boot | JVM ~ | Dockerfile e Buildpacks ✓ | (a) immagine nativa GraalVM ✓ | (a) ✓ | non detto ✓ |
| Rails | ~ | (a) Dockerfile nei progetti nuovi; Kamal 2 ✓ | (d) ~ | (b) con Thruster ✓ | non detto ✓ |
| Django | ~ | (d) ✓ | (d) ~ | non ha un server di produzione ✓ | ~ |
| Laravel | PHP 8.3+ ✓ | nessuna immagine di produzione ✓ | FrankenPHP ✓ | ~ | con FrankenPHP ✓ |
| ASP.NET Core | Windows, Linux, macOS ~ | immagini ufficiali ✓ | (a) Native AOT, con limiti ✓ | (a) Kestrel ✓ | (a) da accendere ✓ |
| Phoenix | BEAM ~ | (a) `phx.gen.release --docker` ✓ | `mix release` ✓ | (a) Bandit ✓ | non detto ✓ |

Fonti: ✓ https://docs.spring.io/spring-boot/reference/packaging/container-images/index.html · ✓ https://docs.spring.io/spring-boot/reference/packaging/native-image/introducing-graalvm-native-images.html · ✓ https://guides.rubyonrails.org/8_0_release_notes.html · ✓ https://docs.djangoproject.com/en/6.1/howto/deployment/ · ✓ https://laravel.com/docs/13.x/deployment · ✓ https://learn.microsoft.com/en-us/aspnet/core/fundamentals/native-aot?view=aspnetcore-11.0 · ✓ https://learn.microsoft.com/en-us/aspnet/core/fundamentals/servers/kestrel/http3?view=aspnetcore-11.0 · ✓ https://phoenix.hexdocs.pm/releases.html

## 10. Ecosistema

| | Prima uscita | Chi lo regge | Pacchetti nel registro | Generatori | Errori in sviluppo |
|---|---|---|---|---|---|
| **Pascal Server Pages** | 2026 | una persona; compilatore (Blaise) di un solo autore | nessun registro; sette librerie nostre | lo scheletro da copiare; il generatore degli oggetti | `--dev`: file, riga e colonna; niente stack (Blaise non lo dà) |
| Spring Boot | 2014 ~ | Broadcom/VMware ~ | Maven Central: 661 801 ✓ | start.spring.io ~ | pagina «whitelabel» ✓ |
| Rails | 2004 ~ | Rails Foundation ✓ | RubyGems: 200 570 ✓ | `rails new`, `generate scaffold` ✓ | pagina di debug e console ✓ |
| Django | 2005 ~ | Django Software Foundation ✓ | PyPI: 980 065 ✓ | `startproject`, `startapp` ~ | traceback dettagliato ✓ |
| Laravel | 2011 ~ | l'azienda Laravel ~ | Packagist: 490 457 ✓ | `laravel new`, kit di partenza ✓ | pagina di debug ✓ |
| ASP.NET Core | 2016 ~ | Microsoft ~ | NuGet: 527 267 ✓ | `dotnet new` ~ | Developer Exception Page ✓ |
| Phoenix | 2015 ~ | non detto sul sito ✓ | Hex: 27 911 ✓ | `mix phx.new`, `phx.gen.*` ✓ | `debug_errors` ✓ |

I conti dei registri sono di tutti i pacchetti di quel linguaggio, non del solo framework.

Fonti: ✓ https://rubygems.org/stats · ✓ https://pypi.org/ · ✓ https://packagist.org/statistics.json · ✓ https://hex.pm/ · ✓ https://rubyonrails.org/foundation · ✓ https://www.djangoproject.com/foundation/ · ✓ https://guides.rubyonrails.org/command_line.html · ✓ https://laravel.com/docs/13.x/errors · ✓ https://learn.microsoft.com/en-us/aspnet/core/fundamentals/error-handling?view=aspnetcore-11.0 · ✓ https://phoenix.hexdocs.pm/Phoenix.Endpoint.html

## Novità degli altri nel 2025–2026

- **Spring Boot 4.0** (novembre 2025): versioni delle API dentro, starter OpenTelemetry; Spring Security ha
  passkey e più fattori, ancora senza TOTP.
- **Rails 8.0 e 8.1**: generatore dell'autenticazione, Solid Queue, Cache e Cable, Propshaft, Kamal 2,
  Thruster; poi lavori che riprendono da dove erano, eventi strutturati. Niente passkey né secondo fattore.
- **Django 6.0 e 6.1**: Tasks senza chi li esegue, parti di modello, middleware per la CSP; poi PBKDF2 a
  1 500 000 giri.
- **Laravel 13** (marzo 2026): passkey in Fortify e nei kit, API delle immagini, risorse JSON:API.
- **ASP.NET Core 10 e 11**: passkey in Identity, eventi dal server; poi Zstandard predefinito, OpenAPI 3.2.
- **Phoenix 1.8** (agosto 2025): collegamenti magici nell'autenticazione generata; Bandit è il server
  predefinito.

## Che cosa ne viene per noi

- **Alla pari o avanti** rispetto a ciò che gli altri hanno dentro: stato di salute e misure, registri,
  lavori in coda e a orario (Django e ASP.NET Core non hanno una coda che resta; Phoenix la prende da terzi),
  migrazioni, secondo fattore a tempo (dentro solo in ASP.NET Core; in Laravel col pacchetto ufficiale),
  limite alle richieste, cliente OpenID Connect.
- **Indietro dove quasi tutti ci sono**: lingue, ORM (dal 2026-12-26 c'è la libreria `pasbernate`: sessione, cascata, criteri attraverso
  un legame, versioni, molti a molti, legami caricati quando servono (`Need`); ancora lontano da Active Record,
  Eloquent o EF Core: c'è un linguaggio di query alla HQL, e le `create table` dalle classi, ma niente caricamento pigro trasparente né schema aggiornato da solo), aggiornamenti dal vivo (ogni altro ha almeno
  la risposta a pezzi), più piattaforme, generatori di partenza.
- **Indietro dove gli altri si stanno muovendo ora**: passkey (Spring Security, Laravel, ASP.NET Core le
  hanno; Rails, Django e Phoenix no), tracce OpenTelemetry (dentro in Spring Boot e ASP.NET Core).
- **Parole d'ordine**: nessuno dei sei ha Argon2id come predefinito (bcrypt o PBKDF2; Phoenix lo
  consiglia). Il nostro PBKDF2 usa SHA-1: passare ad Argon2id resta giusto, ma non è un ritardo sugli altri.
- **Il divario che il codice non chiude**: registri con centinaia di migliaia di pacchetti, fondazioni o
  aziende dietro, vent'anni di uso.

## Non verificato

- Spring Boot: HTTP/3; quali algoritmi di compressione; che non abbia un suo limite alle richieste; `ETag`
  (oltre a `Last-Modified`) per i file statici.
- Rails: `Range`; durata del cookie della sessione generata; il contenuto della 8.2.
- Django: l'ordine con cui `LocaleMiddleware` sceglie; HTTP/2 e HTTP/3 dei server ASGI; i nomi dei
  pacchetti di terzi.
- Laravel: se `cache.headers` con `etag` risponde 304 da sé; `Range`; chi lo regge.
- ASP.NET Core: quale HMAC usa PBKDF2; `Range` per i file statici; l'assenza di un elenco delle sessioni;
  un limite alle richieste condiviso.
- Phoenix: «ricordami» nell'autenticazione generata; i caricamenti verso S3; chi lo regge.
- Tutti gli anni della prima uscita e quasi tutto su chi regge i progetti vengono da conoscenza generale.
