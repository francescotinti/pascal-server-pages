-- L'indirizzo di posta di un utente è unico; dei collegamenti monouso mandati si tiene solo l'impronta.
create unique index if not exists utenti_email on utenti (email);

create table if not exists recuperi (
  id integer primary key,
  utente_id integer,
  impronta text unique,
  scade text,
  usato integer
);
