-- L'area riservata: chi entra (della parola d'ordine solo l'impronta) e il registro di chi ha fatto che cosa.
create table if not exists utenti (
  id integer primary key,
  nome text unique,
  impronta text,
  ruolo text,
  attivo integer,
  creato text,
  ultimo_accesso text
);

create table if not exists registro (
  id integer primary key,
  quando text,
  utente_id integer,
  utente_nome text,
  azione text,
  oggetto text,
  dettaglio text,
  indirizzo text
);
