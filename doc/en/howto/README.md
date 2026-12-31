# How-to guides

**English** · [Italiano](../../howto/README.md)

Thirteen guides, one for each task. Each says what you get, the counterpart in Spring or Hibernate for
those who come from there, the steps with code taken from a running example site (`examples/starter`,
`examples/scheletro`, `examples/bottega`; where no site has the example, from the engine's tests, and the
guide says so), how to try it, the typical errors and where the full reference is. Read them in order or
one at a time.

| Guide | What you get | Coming from Java |
|---|---|---|
| [Start a new site](01-new-site.md) | a folder outside the repository with a page, a controller and the tests | Spring Initializr, quickstart |
| [Write a controller](02-controller.md) | a class that answers an address and chooses the view; several actions in a class | `@Controller`, `@GetMapping` |
| [Write an interceptor](03-interceptor.md) | code before and after the controllers, for the whole site or a part of it | `HandlerInterceptor` |
| [Declare site objects and inject them](04-beans-and-injection.md) | who holds whom, in one file | `applicationContext.xml`, `@Autowired` |
| [Write a view with the site's classes](05-view.md) | the controller's object, the form, the table | JSP, `<form:input>`, DisplayTag |
| [Map an entity and give it a DAO](06-entity-and-dao.md) | a class in a table, found and saved without hand-written SQL | `@Entity`, repository |
| [Use the session](07-session.md) | tracked objects, only the changed columns written, cascade, versions | `Session`, `EntityManager` |
| [Write queries](08-queries.md) | by example, with the query language, by name, with subqueries | Criteria, HQL, named queries |
| [Write a service with declared transactions](09-transactional-service.md) | several DAOs in one transaction, all or nothing | `@Service`, `@Transactional` |
| [Validate a form with declared rules](10-validation.md) | the rules written once, the refusals next to the fields | Bean Validation, `BindingResult` |
| [Change the schema with migrations](11-migrations.md) | numbered files applied at start, the draft of what is missing | Flyway, `hbm2ddl=validate` |
| [Write a REST API with JSON](12-rest-api.md) | verbs, JSON body, statuses, errors as JSON, who may call it | `@RestController`, `ProblemDetail` |
| [Test the site live](13-live-tests.md) | the compiled program started and queried over HTTP | `@SpringBootTest`, `TestRestTemplate` |

The full reference is in [../MANUAL.md](../MANUAL.md) (the pages), [../OBJECTS.md](../OBJECTS.md) (the
site's classes, controllers, DAOs, site file) and [../TECHNICAL.md](../TECHNICAL.md) (the server). The
commands of the guides start from the root of the repository; the tools are prepared by running
`./build.sh` at least once. Identifiers of the example sites are partly in Italian, as in the sources.
