unit AdminProdottiController;

{ GET /admin/prodotti: l'elenco. GET /admin/prodotti/{id}: il modulo di un prodotto; POST lo
  salva, oppure (azione=foto, azione=togli-foto) carica o toglie la sua foto. }

{$mode objfpc}{$H+}

interface

uses
  pspform, BaseController, AdminController, ProdottoModel;

type
  TAdminProdottiController = class(TAdminController)
  protected
    procedure Get; override;
    procedure Post; override;
  end;

  TAdminProdottoController = class(TAdminController)
  private
    function Modulo: TPspForm;
    { Il prodotto dell'indirizzo, messo anche nella scheda per la vista; nil (e 404) se non c'è. }
    function Carica: TProdotto;
    procedure Salva(Prodotto: TProdotto);
    procedure CaricaFoto(Prodotto: TProdotto);
  protected
    procedure Get; override;
    procedure Post; override;
  end;

implementation

uses
  SysUtils, psptable, ModelBase, ElencoModel, SchedaModel;

const
  { una foto più piccola di così non si accetta: nel negozio verrebbe sgranata }
  LATO_MINIMO = 300;

procedure TAdminProdottiController.Get;
var
  Tabella: TPspTable;
  Trovati: TElenco;
  Indice, Riga: Integer;
  Prodotto: TProdotto;
begin
  Tabella := TPspTable(Bean('Tabella'));
  Tabella.Setup('/admin/prodotti', 20);
  Tabella.AddColumn('nome', 'Prodotto', True);
  Tabella.AddColumn('categoria', 'Categoria', True);
  Tabella.AddColumn('prezzo', 'Prezzo', True, 'numero');
  Tabella.AddColumn('giacenza', 'Disponibili', True, 'numero');
  Tabella.AddColumn('azioni', '', False);
  Tabella.ReadRequest('nome');
  Tabella.Total := Prodotti.Quanti;
  Trovati := TElenco(Bean('Elenco'));
  Prodotti.Listino(Tabella.SortColumn, Tabella.Descending, Tabella.Offset, Tabella.PageSize, Trovati);
  for Indice := 0 to Trovati.Conta - 1 do
  begin
    Prodotto := Trovati.Voce(Indice);
    Riga := Tabella.AddRow;
    Tabella.SetCell(Riga, 'nome', Prodotto.Nome);
    Tabella.SetCell(Riga, 'categoria', Prodotto.Categoria);
    Tabella.SetCell(Riga, 'prezzo', Euro(Prodotto.Prezzo));
    Tabella.SetCell(Riga, 'giacenza', IntToStr(Prodotto.Giacenza));
    Tabella.SetCellHtml(Riga, 'azioni', '<a href="admin/prodotti/' + IntToStr(Prodotto.Id) + '">Modifica</a>');
  end;
  { da dove riprende «Rifai le misure di tutte le foto», se l'ultima volta non ha finito }
  TPspForm(Bean('Modulo')).SetValue('da', IntToStr(Intero('continua', 1)));
  Mostra('Prodotti', 'admin/prodotti');
end;

function TAdminProdottoController.Modulo: TPspForm;
begin
  Result := TPspForm(Bean('Modulo'));
end;

function TAdminProdottoController.Carica: TProdotto;
begin
  Result := Prodotti.Trova(Intero('id', 0), '', '');
  if Result = nil then
    NonTrovata
  else
    { la scheda tiene il prodotto e lo libera a fine richiesta }
    TScheda(Bean('Scheda')).Imposta(Result);
end;

procedure TAdminProdottoController.Get;
var
  Prodotto: TProdotto;
begin
  Prodotto := Carica;
  if Prodotto = nil then
    Exit;
  Modulo.SetValue('nome', Prodotto.Nome);
  Modulo.SetValue('descrizione', Prodotto.Descrizione);
  Modulo.SetValue('prezzo', EuroSemplice(Prodotto.Prezzo));
  Modulo.SetValue('giacenza', IntToStr(Prodotto.Giacenza));
  { l'originale tenuto, se c'è: le sue misure, per la vista }
  if OriginaleFoto(Prodotto.Id) <> '' then
    Modulo.SetValue('originale', Format('%d × %d punti', [UploadImageWidth(OriginaleFoto(Prodotto.Id)), UploadImageHeight(OriginaleFoto(Prodotto.Id))]));
  Mostra('Modifica: ' + Prodotto.Nome, 'admin/prodotto');
end;

procedure TAdminProdottoController.Post;
var
  Prodotto: TProdotto;
  Azione: string;
begin
  Prodotto := Carica;
  if Prodotto = nil then
    Exit;
  Azione := Form('azione');
  if Azione = 'foto' then
    CaricaFoto(Prodotto)
  else if Azione = 'rigenera' then
  begin
    if RifaiFoto(Prodotto.Id) then
      Flash('avviso', 'Misure rifatte dall’originale.')
    else
      Flash('avviso', 'Non c’è un originale leggibile da cui rifarle.');
    Redirect('/admin/prodotti/' + IntToStr(Prodotto.Id));
  end
  else if Azione = 'togli-foto' then
  begin
    if TogliFoto(Prodotto.Id) then
      Flash('avviso', 'Foto tolta: torna quella disegnata.');
    Redirect('/admin/prodotti/' + IntToStr(Prodotto.Id));
  end
  else
    Salva(Prodotto);
end;

procedure TAdminProdottoController.Salva(Prodotto: TProdotto);
var
  Dati: TPspForm;
  Centesimi, Giacenza: Integer;
begin
  Dati := Modulo;
  Dati.Bind(['nome', 'descrizione', 'prezzo', 'giacenza']);
  Dati.Required('nome', 'Scrivi il nome.');
  Dati.MaxLength('nome', 120, 'Al massimo 120 caratteri.');
  Dati.MaxLength('descrizione', 1000, 'Al massimo 1000 caratteri.');
  Centesimi := 0;
  if not EuroInCentesimi(Dati.Value('prezzo'), Centesimi) or (Centesimi < 1) then
    Dati.Reject('prezzo', 'Scrivi un prezzo, per esempio 12,50.');
  Giacenza := StrToIntDef(Dati.Value('giacenza'), -1);
  if (Length(Dati.Value('giacenza')) > 5) or (Giacenza < 0) then
    Dati.Reject('giacenza', 'Un numero da 0 a 99999.');
  if not Dati.Valid then
  begin
    Mostra('Modifica: ' + Prodotto.Nome, 'admin/prodotto');
    Exit;
  end;
  Prodotti.Aggiorna(Prodotto.Id, Dati.Value('nome'), Dati.Value('descrizione'), Centesimi, Giacenza);
  Flash('avviso', 'Prodotto salvato.');
  Redirect('/admin/prodotti/' + IntToStr(Prodotto.Id));
end;

procedure TAdminProdottoController.CaricaFoto(Prodotto: TProdotto);
const
  PROVA = 'prova-foto.jpg';
var
  Tipo: string;
  Salvata: Boolean;
begin
  Tipo := '';
  if FileCount = 1 then
    { il tipo vero, dai primi byte del file: quello dichiarato dal browser non conta }
    Tipo := FileKind(1);
  if EstensioneFoto(Tipo) = '' then
    Flash('avviso', 'Scegli una foto JPEG, PNG o WebP.')
  else if (FileImageWidth(1) < LATO_MINIMO) or (FileImageHeight(1) < LATO_MINIMO) then
    Flash('avviso', Format('La foto è troppo piccola: servono almeno %d punti per lato.', [LATO_MINIMO]))
  else
  begin
    { prima una prova: se l'immagine non si legge, la foto di prima resta dov'è }
    DeleteUpload(PROVA);
    Salvata := SaveImage(1, PROVA, LATI_FOTO[0], LATI_FOTO[0]);
    DeleteUpload(PROVA);
    if Salvata then
    begin
      TogliFoto(Prodotto.Id);
      { l'originale si tiene, ma nessun indirizzo lo serve (ha ancora i dati della fotocamera);
        al negozio vanno le tre misure rifatte da lì, riscritte come JPEG: lo stesso percorso
        di «Rifai le misure» }
      Salvata := SaveFile(1, NomeOriginale(Prodotto.Id, EstensioneFoto(Tipo))) and RifaiFoto(Prodotto.Id);
    end;
    if Salvata then
      Flash('avviso', 'Foto caricata.')
    else
      Flash('avviso', 'La foto non si legge o è troppo grande.');
  end;
  Redirect('/admin/prodotti/' + IntToStr(Prodotto.Id));
end;

{ Rifà le misure di tutte le foto dai loro originali, per quando cambiano misure o ritaglio.
  Lavora per al più due secondi alla volta (una richiesta ha un tempo massimo): se non ha finito,
  la pagina propone di continuare dal prodotto a cui è arrivata. }
procedure TAdminProdottiController.Post;
const
  TEMPO_MS = 2000;
var
  Inizio: QWord;
  Id, Ultimo, Rifatte, NonLette: Integer;
begin
  if Form('azione') <> 'rigenera' then
  begin
    Redirect('/admin/prodotti');
    Exit;
  end;
  Inizio := GetTickCount64;
  Ultimo := Prodotti.UltimoId;
  Rifatte := 0;
  NonLette := 0;
  Id := StrToIntDef(Form('da'), 1);
  if Id < 1 then
    Id := 1;
  while (Id <= Ultimo) and (GetTickCount64 - Inizio < TEMPO_MS) do
  begin
    if OriginaleFoto(Id) <> '' then
    begin
      if RifaiFoto(Id) then
        Inc(Rifatte)
      else
        Inc(NonLette);
    end;
    Inc(Id);
  end;
  if Id <= Ultimo then
  begin
    Flash('avviso', Format('Rifatte %d foto fin qui (%d non leggibili): continua per le altre.', [Rifatte, NonLette]));
    Redirect('/admin/prodotti?continua=' + IntToStr(Id));
  end
  else
  begin
    Flash('avviso', Format('Foto rifatte: %d. Originali non leggibili: %d.', [Rifatte, NonLette]));
    Redirect('/admin/prodotti');
  end;
end;

end.
