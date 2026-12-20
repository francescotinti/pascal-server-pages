-- La tabella delle note. Un cambio dello schema è un file nuovo in coda (002_….sql): questo, una volta
-- applicato, non si tocca più. «if not exists» serve solo a chi ha una base di quando la tabella la creava
-- global.psp; in un sito nuovo si può togliere.
create table if not exists note (
  id integer primary key,
  titolo text not null,
  testo text,
  creata text
);
