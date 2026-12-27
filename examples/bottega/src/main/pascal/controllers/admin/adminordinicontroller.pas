{ Gli ordini nell'area riservata: una classe, un'azione per indirizzo e metodo (context.xml).
  GET /admin/ordini: l'elenco in una tabella ordinabile (Elenco).
  GET /admin/ordini/(codice): un ordine (Scheda); POST cambia il suo stato (CambiaStato). }
unit adminordinicontroller;

interface

uses
  basecontroller, admincontroller;

type
  TAdminOrdiniController = class(TAdminController)
  published
    procedure Elenco;
    procedure Scheda(const Codice: string);
    procedure CambiaStato(const Codice, Stato: string);
  end;

implementation

uses
  SysUtils, Generics.Collections, pspbean, psptable, modelbase, ordinemodel, opzionimodel;

procedure TAdminOrdiniController.Elenco;
var
  Tabella: TPspTable;
  Trovati: TList<TPspBean>;
  Indice, Riga: Int;
  Ordine: TOrdine;
begin
  Tabella := TPspTable(Bean('Tabella'));
  Tabella.Setup('/admin/ordini', 20);
  Tabella.EmptyText := 'Nessun ordine.';
  Tabella.AddColumn('codice', 'Ordine', True);
  Tabella.AddColumn('creato', 'Data', True);
  Tabella.AddColumn('cliente', 'Cliente', False);
  Tabella.AddColumn('stato', 'Stato', True);
  Tabella.AddColumn('totale', 'Totale', True, 'numero');
  Tabella.ReadRequest('creato');
  { il DAO generico: conta, ordina e legge la pagina }
  Trovati := TList<TPspBean>.Create();
  Ordini.PerTabella(Tabella, Trovati);
  begin
    for Indice := 0 to Trovati.Count - 1 do
    begin
      Ordine := TOrdine(Trovati[Indice]);
      Riga := Tabella.AddRow();
      Tabella.SetCellHtml(Riga, 'codice', '<a href="admin/ordini/' + Html(Ordine.Codice) + '">' + Html(Ordine.Codice) + '</a>');
      Tabella.SetCell(Riga, 'creato', DataOra(Ordine.Creato));
      Tabella.SetCell(Riga, 'cliente', Ordine.Destinatario);
      Tabella.SetCell(Riga, 'stato', Ordine.Stato);
      Tabella.SetCell(Riga, 'totale', Euro(Ordine.TotaleCent));
    end;
  end;
  Mostra('Ordini', 'admin/ordini');
end;

procedure TAdminOrdiniController.Scheda(const Codice: string);
var
  Stati: TOpzioni;
  Indice: Int;
  Trovato: TOrdine;
begin
  Trovato := Ordini.Trova(Codice);
  if Trovato = nil then
  begin
    NonTrovata();
    Exit;
  end;
  TRicevuta(Bean('Ricevuta')).Imposta(Trovato);
  { gli stati fra cui scegliere, con quello in vigore già scelto }
  Stati := TOpzioni(Bean('Pagamenti'));
  for Indice := 0 to High(STATI_ORDINE) do
    Stati.Aggiungi(STATI_ORDINE[Indice], STATI_ORDINE[Indice], '', 0);
  Stati.Scelta := Trovato.Stato;
  Mostra('Ordine ' + Codice, 'admin/ordine');
end;

procedure TAdminOrdiniController.CambiaStato(const Codice, Stato: string);
var
  Indice: Int;
  Ammesso: Boolean;
begin
  Ammesso := False;
  for Indice := 0 to High(STATI_ORDINE) do
    if STATI_ORDINE[Indice] = Stato then
      Ammesso := True;
  if not Ammesso then
    Flash('avviso', 'Stato non valido.')
  else if Ordini.CambiaStato(Codice, Stato) then
  begin
    Registra('ordine.stato', Codice, Stato);
    Flash('avviso', 'Ordine ' + Codice + ': ' + Stato + '.');
  end
  else
  begin
    NonTrovata();
    Exit;
  end;
  Redirect('/admin/ordini/' + Codice);
end;

end.
