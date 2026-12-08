unit OrdineDao;

{ Gli ordini: crearne uno, rileggerlo. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, BaseDao, CarrelloModel, ModuloModel, OrdineModel;

type
  TOrdineDao = class(TBaseDao)
  public
    { Crea l'ordine in una transazione, scalando le giacenze solo se bastano. Restituisce il
      codice dell'ordine, oppure '' se nel frattempo un prodotto è finito (nulla è stato scritto). }
    function Crea(Carrello: TCarrello; Dati: TModulo; const Spedizione: string;
      SpedizioneCent: Integer; const Modo: string): string;
    { Riempie Ordine con l'ordine che ha quel codice. Falso se non c'è. }
    function Trova(const Codice: string; Ordine: TOrdine): Boolean;
  end;

implementation

uses
  ModelBase;

function TOrdineDao.Crea(Carrello: TCarrello; Dati: TModulo; const Spedizione: string;
  SpedizioneCent: Integer; const Modo: string): string;
var
  Indice, Supplemento, IdOrdine: Integer;
  Stato: string;
begin
  Result := '';
  Supplemento := 0;
  if Modo = 'contrassegno' then
    Supplemento := CONTRASSEGNO_CENT;
  if Modo = 'carta' then
    Stato := 'pagato'
  else if Modo = 'bonifico' then
    Stato := 'in attesa del bonifico'
  else
    Stato := 'da pagare alla consegna';
  Db.BeginTransaction(BASE);
  try
    { le giacenze scendono solo se bastano: due clienti non comprano lo stesso ultimo pezzo }
    for Indice := 0 to Carrello.Conta - 1 do
    begin
      Db.Prepare(BASE, 'update prodotti set giacenza = giacenza - :q where id = :id and giacenza >= :q2');
      Db.Param('q', Carrello.Riga(Indice).Quanti);
      Db.Param('q2', Carrello.Riga(Indice).Quanti);
      Db.Param('id', Carrello.Riga(Indice).Id);
      if Db.Execute <> 1 then
      begin
        Db.Rollback(BASE);
        Exit;
      end;
    end;
    Db.Prepare(BASE, 'insert into ordini (creato, stato, nome, cognome, email, telefono, indirizzo, cap, citta, provincia, paese, note, ' +
      'spedizione, spedizione_cent, pagamento, supplemento_cent, merce_cent, totale_cent) values ' +
      '(:creato, :stato, :nome, :cognome, :email, :telefono, :indirizzo, :cap, :citta, :provincia, :paese, :note, ' +
      ':sped, :spedc, :pag, :supp, :merce, :tot)');
    Db.Param('creato', FormatDateTime('yyyy-mm-dd hh:nn', Now));
    Db.Param('stato', Stato);
    Db.Param('nome', Dati.Valore('nome'));
    Db.Param('cognome', Dati.Valore('cognome'));
    Db.Param('email', Dati.Valore('email'));
    Db.Param('telefono', Dati.Valore('telefono'));
    Db.Param('indirizzo', Dati.Valore('indirizzo'));
    Db.Param('cap', Dati.Valore('cap'));
    Db.Param('citta', Dati.Valore('citta'));
    Db.Param('provincia', Dati.Valore('provincia'));
    Db.Param('paese', Dati.Valore('paese'));
    Db.Param('note', Dati.Valore('note'));
    Db.Param('sped', Spedizione);
    Db.Param('spedc', SpedizioneCent);
    Db.Param('pag', Modo);
    Db.Param('supp', Supplemento);
    Db.Param('merce', Carrello.Subtotale);
    Db.Param('tot', Carrello.Subtotale + SpedizioneCent + Supplemento);
    Db.Execute;
    IdOrdine := Db.LastId(BASE);
    Result := 'BT' + FormatDateTime('yyyy', Now) + '-' + Format('%.5d', [IdOrdine]);
    Db.Prepare(BASE, 'update ordini set codice = :c where id = :id');
    Db.Param('c', Result);
    Db.Param('id', IdOrdine);
    Db.Execute;
    for Indice := 0 to Carrello.Conta - 1 do
    begin
      Db.Prepare(BASE, 'insert into ordini_righe (ordine_id, prodotto_id, nome, quanti, prezzo_cent) values (:o, :p, :n, :q, :c)');
      Db.Param('o', IdOrdine);
      Db.Param('p', Carrello.Riga(Indice).Id);
      Db.Param('n', Carrello.Riga(Indice).Nome);
      Db.Param('q', Carrello.Riga(Indice).Quanti);
      Db.Param('c', Carrello.Riga(Indice).Prezzo);
      Db.Execute;
    end;
    Db.Commit(BASE);
  except
    try
      Db.Rollback(BASE);
    except
    end;
    raise;
  end;
end;

function TOrdineDao.Trova(const Codice: string; Ordine: TOrdine): Boolean;
var
  IdOrdine: Integer;
  Recapito: string;
begin
  Db.Prepare(BASE, 'select o.*, coalesce(p.nome, o.paese) as paese_nome from ordini o left join paesi p on p.codice = o.paese where o.codice = :c');
  Db.Param('c', Codice);
  Result := not Db.EOF;
  if not Result then
    Exit;
  IdOrdine := Db.FieldInt('id');
  Ordine.Codice := Db.Field('codice');
  Ordine.Stato := Db.Field('stato');
  Ordine.Destinatario := Db.Field('nome') + ' ' + Db.Field('cognome');
  Recapito := Db.Field('indirizzo') + ', ' + Db.Field('cap') + ' ' + Db.Field('citta');
  if Db.Field('provincia') <> '' then
    Recapito := Recapito + ' (' + Db.Field('provincia') + ')';
  Ordine.Recapito := Recapito + ', ' + Db.Field('paese_nome');
  Ordine.Email := Db.Field('email');
  Ordine.Spedizione := Db.Field('spedizione');
  Ordine.Pagamento := Db.Field('pagamento');
  Ordine.SpedizioneCent := Db.FieldInt('spedizione_cent');
  Ordine.SupplementoCent := Db.FieldInt('supplemento_cent');
  Ordine.MerceCent := Db.FieldInt('merce_cent');
  Ordine.TotaleCent := Db.FieldInt('totale_cent');
  Db.Prepare(BASE, 'select nome, quanti, prezzo_cent from ordini_righe where ordine_id = :o order by id');
  Db.Param('o', IdOrdine);
  while not Db.EOF do
  begin
    Ordine.AggiungiRiga(Db.Field('nome'), Db.FieldInt('quanti'), Db.FieldInt('quanti') * Db.FieldInt('prezzo_cent'));
    Db.Next;
  end;
end;

end.
