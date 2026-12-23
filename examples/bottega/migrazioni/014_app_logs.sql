-- Le righe dei registri del programma che meritano di essere rilette (avvisi ed errori): le scrive
-- l'appender Database dei registri, se il file dei registri (--log-config) ne ha uno su questa
-- tabella; l'appender non crea tabelle. Si leggono in /admin/errori. logged_at è un istante
-- nell'ora universale (si rilegge con DB.FieldInstant); request è l'identificativo della richiesta.
create table if not exists app_logs (
  id integer primary key,
  logged_at text,
  level text,
  logger text,
  request text,
  message text
);
create index if not exists app_logs_level on app_logs (level, id);
