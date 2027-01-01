-- Indirizzi dei prodotti per i motori di ricerca: lo «slug» ricavato dal nome e l'indirizzo completo,
-- categoria/slug. Li riempie il file 010; quelli dei prodotti creati dopo, il DAO.
alter table prodotti add column slug varchar(190);
alter table prodotti add column indirizzo text;
