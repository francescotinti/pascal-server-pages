-- Le righe dei registri del programma che meritano di essere rilette (avvisi ed errori): le scrive
-- l'appender Database dei registri, se il file dei registri (--log-config) ne ha uno su questa
-- tabella; l'appender non crea tabelle. Si leggono in /admin/errori. request è l'identificativo della
-- richiesta. logged_at è un istante (si rilegge con DB.FieldInstant): datetime(3), coi millesimi,
-- nell'ora universale che l'appender manda; il tipo timestamp la leggerebbe come ora della sessione.
create table app_logs (
  id integer primary key auto_increment,
  logged_at datetime(3),
  level varchar(20),
  logger text,
  request text,
  message text
) default charset=utf8mb4 collate=utf8mb4_bin;
create index app_logs_level on app_logs (level, id);
