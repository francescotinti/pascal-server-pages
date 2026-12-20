-- Le tabelle della prova: una nota e il conto di quante ce ne sono, tenuto da un trigger
-- (il suo corpo ha i punti e virgola: il file si divide lo stesso nel modo giusto).
create table note (
  id integer primary key,
  testo text not null
);

create table conti (quante integer not null);
insert into conti (quante) values (0);

create trigger note_contate after insert on note
begin
  update conti set quante = quante + 1;
end;
