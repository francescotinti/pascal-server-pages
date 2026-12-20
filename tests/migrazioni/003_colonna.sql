-- run-if-zero: select count(*) from pragma_table_info('note') where name = 'scritta_il'
-- La colonna si aggiunge solo dove manca: su una base che l'ha già il file risulta applicato lo stesso.
alter table note add column scritta_il text not null default '';
