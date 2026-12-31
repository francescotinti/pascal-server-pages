# How-to: come si fa

[English](../en/howto/README.md) · **Italiano**

Tredici guide, una per compito. Ognuna dice che cosa si ottiene, il corrispondente in Spring o in Hibernate
per chi viene da lì, i passi col codice preso da un sito d'esempio che gira (`examples/starter`,
`examples/scheletro`, `examples/bottega`; dove un sito non ha l'esempio, dai test del motore, e la guida lo
dice), come provarlo, gli errori tipici e dove sta il riferimento completo. Si leggono nell'ordine o una per
volta.

| Guida | Che cosa si ottiene | Per chi viene da Java |
|---|---|---|
| [Cominciare un sito nuovo](01-sito-nuovo.md) | una cartella fuori dal repository con una pagina, un controller e le prove | Spring Initializr, quickstart |
| [Scrivere un controller](02-controller.md) | una classe che risponde a un indirizzo e sceglie la vista; più azioni in una classe | `@Controller`, `@GetMapping` |
| [Scrivere un intercettore](03-intercettore.md) | codice prima e dopo i controller, per tutto il sito o per un pezzo | `HandlerInterceptor` |
| [Dichiarare oggetti del sito e iniettarli](04-oggetti-e-iniezione.md) | chi tiene chi, in un file solo | `applicationContext.xml`, `@Autowired` |
| [Scrivere una vista con le classi del sito](05-vista.md) | l'oggetto del controller, il modulo, la tabella | JSP, `<form:input>`, DisplayTag |
| [Mappare un'entità e darle un DAO](06-entita-e-dao.md) | una classe in una tabella, trovata e salvata senza SQL scritto | `@Entity`, repository |
| [Usare la sessione](07-sessione.md) | oggetti seguiti, scritte le sole colonne cambiate, cascata, versioni | `Session`, `EntityManager` |
| [Scrivere le query](08-query.md) | per esempio, col linguaggio di query, per nome, con le sottoquery | Criteria, HQL, named queries |
| [Scrivere un servizio con le transazioni dichiarate](09-servizio-transazionale.md) | più DAO in una transazione sola, tutto o niente | `@Service`, `@Transactional` |
| [Validare un modulo con le regole dichiarate](10-validazione.md) | le regole scritte una volta, i rifiuti accanto ai campi | Bean Validation, `BindingResult` |
| [Cambiare lo schema con le migrazioni](11-migrazioni.md) | file numerati applicati all'avvio, la bozza di ciò che manca | Flyway, `hbm2ddl=validate` |
| [Scrivere un'API REST con JSON](12-api-rest.md) | verbi, corpo JSON, stati, errori in JSON, chi può chiamarla | `@RestController`, `ProblemDetail` |
| [Provare il sito dal vivo](13-prove-dal-vivo.md) | il programma compilato avviato e interrogato in HTTP | `@SpringBootTest`, `TestRestTemplate` |

Il riferimento completo è in [../MANUALE.md](../MANUALE.md) (le pagine), [../OGGETTI.md](../OGGETTI.md) (le
classi del sito, controller, DAO, file del sito) e [../TECNICO.md](../TECNICO.md) (il server). I comandi
delle guide partono dalla radice del repository; gli strumenti si preparano con `./build.sh` almeno una volta.
