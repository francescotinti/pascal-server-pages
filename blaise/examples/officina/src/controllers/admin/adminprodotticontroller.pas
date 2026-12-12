{ GET /admin/prodotti: l'elenco, anche di ciò che è fuori vendita; POST rifà le misure di tutte le
  foto. GET /admin/prodotti/nuovo e /admin/prodotti/(id): il modulo di un prodotto; POST lo crea
  o lo salva, oppure (campo azione) aggiunge, toglie, sposta o rifà le sue foto. }
unit adminprodotticontroller;

interface

uses
  pspform, basecontroller, admincontroller, prodottomodel;

type
  TAdminProdottiController = class(TAdminController)
  private
    { Le foto caricate quando ogni prodotto ne aveva una sola: le mette nella tabella delle foto. }
    procedure ConvertiFotoVecchie;
  protected
    procedure Get; override;
    procedure Post; override;
  end;

  TAdminProdottoController = class(TAdminController)
  private
    function Modulo: TPspForm;
    function Nuovo: Boolean;
    { Il prodotto dell'indirizzo, messo anche nella scheda per la vista; nil (e 404) se non c'è. }
    function Carica: TProdotto;
    { Legge e controlla i campi del modulo; falso se qualcosa non va (gli errori sono nel modulo). }
    function Controlla(var Centesimi, Giacenza, PesoG, CategoriaId: Int): Boolean;
    { Quante foto ha e le misure dei loro originali, per la vista. }
    procedure DescriviFoto(Prodotto: TProdotto);
    procedure MostraModulo(Prodotto: TProdotto);
    procedure Crea;
    procedure Salva(Prodotto: TProdotto);
    procedure AggiungiFoto(Prodotto: TProdotto);
    procedure CambiaFoto(Prodotto: TProdotto; const Azione: string);
  protected
    procedure Get; override;
    procedure Post; override;
  end;

implementation

uses
  SysUtils, DateUtils, psputil, psptable, adminconfig, modelbase, elencomodel, schedamodel, categoriamodel;

const
  { una foto più piccola di così non si accetta: nel negozio verrebbe sgranata }
  LATO_MINIMO = 300;
  { quanto può lavorare una richiesta sulle foto prima di proporre di continuare }
  TEMPO_MS = 2000;

procedure TAdminProdottiController.ConvertiFotoVecchie;
var
  Inizio: Int64;
  ProdottoId, Ultimo, Indice, Taglia, FotoId: Int;
  Vecchio: string;
begin
  { fra più richieste insieme, una sola cerca (adminconfig) }
  if not PrendiRicercaFotoVecchie() then
    Exit;
  Inizio := InstantNow().ToUnixMillis();
  Ultimo := Prodotti().UltimoId();
  for ProdottoId := 1 to Ultimo do
    for Indice := 0 to High(ESTENSIONI_FOTO) do
    begin
      Vecchio := NomeOriginaleVecchio(ProdottoId, ESTENSIONI_FOTO[Indice]);
      if not UploadExists(Vecchio) or Fotografie().UsaOriginale(Vecchio) then
        Continue;
      if InstantNow().ToUnixMillis() - Inizio > TEMPO_MS then
      begin
        { troppe per una richiesta sola: la prossima apertura dell'elenco continua }
        RimettiRicercaFotoVecchie();
        Exit;
      end;
      { l'originale resta col suo nome; le misure si rifanno con i nomi nuovi }
      FotoId := Fotografie().Aggiungi(ProdottoId);
      Fotografie().ImpostaOriginale(FotoId, Vecchio);
      if RifaiFoto(FotoId) then
        for Taglia := 0 to High(TAGLIE_FOTO) do
          DeleteUpload(NomeFotoVecchia(ProdottoId, TAGLIE_FOTO[Taglia]))
      else
        Fotografie().Togli(FotoId);
    end;
end;

procedure TAdminProdottiController.Get;
var
  Tabella: TPspTable;
  Trovati: TElenco;
  Indice, Riga: Int;
  Prodotto: TProdotto;
begin
  ConvertiFotoVecchie();
  Tabella := TPspTable(Bean('Tabella'));
  Tabella.Setup('/admin/prodotti', 20);
  Tabella.AddColumn('nome', 'Prodotto', True);
  Tabella.AddColumn('categoria', 'Categoria', True);
  Tabella.AddColumn('prezzo', 'Prezzo', True, 'numero');
  Tabella.AddColumn('giacenza', 'Disponibili', True, 'numero');
  Tabella.AddColumn('stato', 'Nel negozio', False);
  Tabella.AddColumn('azioni', '', False);
  Tabella.ReadRequest('nome');
  Tabella.Total := Prodotti().Quanti(True);
  Trovati := TElenco(Bean('Elenco'));
  Prodotti().Listino(Tabella.SortColumn, Tabella.Descending, Tabella.Offset, Tabella.PageSize, Trovati, True);
  for Indice := 0 to Trovati.Conta - 1 do
  begin
    Prodotto := Trovati.Voce(Indice);
    Riga := Tabella.AddRow();
    Tabella.SetCell(Riga, 'nome', Prodotto.Nome);
    Tabella.SetCell(Riga, 'categoria', Prodotto.Categoria);
    Tabella.SetCell(Riga, 'prezzo', Euro(Prodotto.Prezzo));
    Tabella.SetCell(Riga, 'giacenza', IntToStr(Prodotto.Giacenza));
    if Prodotto.InVendita then
      Tabella.SetCell(Riga, 'stato', 'in vendita')
    else
      Tabella.SetCell(Riga, 'stato', 'fuori vendita');
    Tabella.SetCellHtml(Riga, 'azioni', '<a href="admin/prodotti/' + IntToStr(Prodotto.Id) + '">Modifica</a>');
  end;
  { da dove riprende «Rifai le misure di tutte le foto», se l'ultima volta non ha finito }
  TPspForm(Bean('Modulo')).SetValue('da', IntToStr(Intero('continua', 1)));
  Mostra('Prodotti', 'admin/prodotti');
end;

{ Rifà le misure di tutte le foto dai loro originali, per quando cambiano misure o ritaglio.
  Lavora per al più due secondi alla volta (una richiesta ha un tempo massimo): se non ha finito,
  la pagina propone di continuare dalla foto a cui è arrivata. }
procedure TAdminProdottiController.Post;
var
  Inizio: Int64;
  FotoId, Ultima, Rifatte, NonLette: Int;
begin
  if Form('azione') <> 'rigenera' then
  begin
    Redirect('/admin/prodotti');
    Exit;
  end;
  Inizio := InstantNow().ToUnixMillis();
  Ultima := Fotografie().UltimoId();
  Rifatte := 0;
  NonLette := 0;
  FotoId := Numero(Form('da'), 1);
  if FotoId < 1 then
    FotoId := 1;
  while (FotoId <= Ultima) and (InstantNow().ToUnixMillis() - Inizio < TEMPO_MS) do
  begin
    if Fotografie().Originale(FotoId) <> '' then
    begin
      if RifaiFoto(FotoId) then
        Rifatte := Rifatte + 1
      else
        NonLette := NonLette + 1;
    end;
    FotoId := FotoId + 1;
  end;
  if FotoId <= Ultima then
  begin
    Flash('avviso', 'Rifatte ' + IntToStr(Rifatte) + ' foto fin qui (' + IntToStr(NonLette) + ' non leggibili): continua per le altre.');
    Redirect('/admin/prodotti?continua=' + IntToStr(FotoId));
  end
  else
  begin
    Registra('foto.rifatte', 'tutte', IntToStr(Rifatte) + ' rifatte, ' + IntToStr(NonLette) + ' non leggibili');
    Flash('avviso', 'Foto rifatte: ' + IntToStr(Rifatte) + '. Originali non leggibili: ' + IntToStr(NonLette) + '.');
    Redirect('/admin/prodotti');
  end;
end;

function TAdminProdottoController.Modulo: TPspForm;
begin
  Result := TPspForm(Bean('Modulo'));
end;

function TAdminProdottoController.Nuovo: Boolean;
begin
  Result := QueryString('id') = 'nuovo';
end;

function TAdminProdottoController.Carica: TProdotto;
begin
  Result := Prodotti().PerAmministrazione(Intero('id', 0));
  if Result = nil then
    NonTrovata()
  else
    { la scheda tiene il prodotto e lo libera a fine richiesta }
    TScheda(Bean('Scheda')).Imposta(Result);
end;

procedure TAdminProdottoController.DescriviFoto(Prodotto: TProdotto);
var
  Scheda: TScheda;
  Posizione: Int;
  Originale: string;
begin
  Scheda := TScheda(Bean('Scheda'));
  Scheda.QuanteFoto := Fotografie().Quante(Prodotto.Id);
  for Posizione := 1 to Scheda.QuanteFoto do
  begin
    Originale := Fotografie().Originale(Fotografie().AllaPosizione(Prodotto.Id, Posizione));
    if (Originale <> '') and UploadExists(Originale) then
      Modulo().SetValue('originale-' + IntToStr(Posizione), IntToStr(UploadImageWidth(Originale)) + ' × ' + IntToStr(UploadImageHeight(Originale)) + ' punti');
  end;
end;

procedure TAdminProdottoController.MostraModulo(Prodotto: TProdotto);
begin
  if Prodotto = nil then
  begin
    Modulo().SetValue('id', 'nuovo');
    Mostra('Nuovo prodotto', 'admin/prodotto');
  end
  else
  begin
    Modulo().SetValue('id', IntToStr(Prodotto.Id));
    Modulo().SetValue('indirizzo', Prodotto.Indirizzo);
    DescriviFoto(Prodotto);
    Mostra('Modifica: ' + Prodotto.Nome, 'admin/prodotto');
  end;
end;

procedure TAdminProdottoController.Get;
var
  Prodotto: TProdotto;
begin
  if Nuovo() then
  begin
    Modulo().SetValue('giacenza', '0');
    Modulo().SetValue('peso', '0');
    Modulo().SetValue('colore', '#888888');
    MostraModulo(nil);
    Exit;
  end;
  Prodotto := Carica();
  if Prodotto = nil then
    Exit;
  Modulo().SetValue('nome', Prodotto.Nome);
  Modulo().SetValue('descrizione', Prodotto.Descrizione);
  Modulo().SetValue('categoria', IntToStr(Prodotto.CategoriaId));
  Modulo().SetValue('prezzo', EuroSemplice(Prodotto.Prezzo));
  Modulo().SetValue('giacenza', IntToStr(Prodotto.Giacenza));
  Modulo().SetValue('peso', IntToStr(Prodotto.PesoG));
  Modulo().SetValue('colore', Prodotto.Colore);
  Modulo().SetValue('in_vendita', IntToStr(Ord(Prodotto.InVendita)));
  MostraModulo(Prodotto);
end;

procedure TAdminProdottoController.Post;
var
  Prodotto: TProdotto;
  Azione: string;
begin
  if Nuovo() then
  begin
    Crea();
    Exit;
  end;
  Prodotto := Carica();
  if Prodotto = nil then
    Exit;
  Azione := Form('azione');
  if Azione = 'foto' then
    AggiungiFoto(Prodotto)
  else if (Azione = 'togli-foto') or (Azione = 'foto-su') or (Azione = 'foto-giu') or (Azione = 'rigenera') then
    CambiaFoto(Prodotto, Azione)
  else
    Salva(Prodotto);
end;

function TAdminProdottoController.Controlla(var Centesimi, Giacenza, PesoG, CategoriaId: Int): Boolean;
var
  Dati: TPspForm;
  Categoria: TCategoria;
begin
  Dati := Modulo();
  Dati.Bind(['nome', 'descrizione', 'categoria', 'prezzo', 'giacenza', 'peso', 'colore', 'in_vendita']);
  Dati.Required('nome', 'Scrivi il nome.');
  Dati.MaxLength('nome', 120, 'Al massimo 120 caratteri.');
  Dati.MaxLength('descrizione', 1000, 'Al massimo 1000 caratteri.');
  Centesimi := 0;
  if not EuroInCentesimi(Dati.Value('prezzo'), Centesimi) or (Centesimi < 1) then
    Dati.Reject('prezzo', 'Scrivi un prezzo, per esempio 12,50.');
  Giacenza := Numero(Dati.Value('giacenza'), -1);
  if (Length(Dati.Value('giacenza')) > 5) or (Giacenza < 0) then
    Dati.Reject('giacenza', 'Un numero da 0 a 99999.');
  PesoG := Numero(Dati.Value('peso'), -1);
  if (Length(Dati.Value('peso')) > 6) or (PesoG < 0) then
    Dati.Reject('peso', 'Il peso in grammi, da 0 a 999999.');
  if not ColoreValido(Dati.Value('colore')) then
    Dati.Reject('colore', 'Un colore come #a0522d.');
  CategoriaId := 0;
  if Length(Dati.Value('categoria')) <= 9 then
    CategoriaId := Numero(Dati.Value('categoria'), 0);
  Categoria := TCategoria.Create();
  if not Categorie().Trova(CategoriaId, Categoria) then
    Dati.Reject('categoria', 'Scegli una categoria.');
  Result := Dati.Valid();
end;

procedure TAdminProdottoController.Crea;
var
  Centesimi, Giacenza, PesoG, CategoriaId, Id: Int;
begin
  if not Controlla(Centesimi, Giacenza, PesoG, CategoriaId) then
  begin
    MostraModulo(nil);
    Exit;
  end;
  Id := Prodotti().Crea(Modulo().Value('nome'), Modulo().Value('descrizione'), PspUrlSlug(Modulo().Value('nome')),
    LowerCase(Modulo().Value('colore')), CategoriaId, Centesimi, Giacenza, PesoG);
  Registra('prodotto.creato', Modulo().Value('nome'), 'numero ' + IntToStr(Id));
  Flash('avviso', 'Prodotto creato, ancora fuori vendita: aggiungi le foto, poi mettilo in vendita.');
  Redirect('/admin/prodotti/' + IntToStr(Id));
end;

procedure TAdminProdottoController.Salva(Prodotto: TProdotto);
var
  Centesimi, Giacenza, PesoG, CategoriaId: Int;
begin
  if not Controlla(Centesimi, Giacenza, PesoG, CategoriaId) then
  begin
    MostraModulo(Prodotto);
    Exit;
  end;
  Prodotti().Aggiorna(Prodotto.Id, Modulo().Value('nome'), Modulo().Value('descrizione'), LowerCase(Modulo().Value('colore')),
    CategoriaId, Centesimi, Giacenza, PesoG, Modulo().Value('in_vendita') = '1');
  if Prodotto.InVendita and (Modulo().Value('in_vendita') <> '1') then
  begin
    Registra('prodotto.fuori-vendita', Modulo().Value('nome'), '');
    Flash('avviso', 'Prodotto salvato e tolto dalla vendita: il negozio non lo mostra più.');
  end
  else if (not Prodotto.InVendita) and (Modulo().Value('in_vendita') = '1') then
  begin
    Registra('prodotto.in-vendita', Modulo().Value('nome'), '');
    Flash('avviso', 'Prodotto salvato e messo in vendita.');
  end
  else
  begin
    Registra('prodotto.modificato', Modulo().Value('nome'), 'prezzo ' + Euro(Centesimi) + ', disponibili ' + IntToStr(Giacenza));
    Flash('avviso', 'Prodotto salvato.');
  end;
  Redirect('/admin/prodotti/' + IntToStr(Prodotto.Id));
end;

procedure TAdminProdottoController.AggiungiFoto(Prodotto: TProdotto);
var
  Tipo, Prova: string;
  FotoId: Int;
  Salvata: Boolean;
begin
  Tipo := '';
  if FileCount() = 1 then
    { il tipo vero, dai primi byte del file: quello dichiarato dal browser non conta }
    Tipo := FileKind(1);
  if Fotografie().Quante(Prodotto.Id) >= FOTO_MASSIME then
    Flash('avviso', 'Un prodotto ha al massimo ' + IntToStr(FOTO_MASSIME) + ' foto: togline una.')
  else if EstensioneFoto(Tipo) = '' then
    Flash('avviso', 'Scegli una foto JPEG, PNG o WebP.')
  else if (FileImageWidth(1) < LATO_MINIMO) or (FileImageHeight(1) < LATO_MINIMO) then
    Flash('avviso', 'La foto è troppo piccola: servono almeno ' + IntToStr(LATO_MINIMO) + ' punti per lato.')
  else
  begin
    { prima una prova: una foto che non si legge non lascia né file né righe. Il nome è di questa
      richiesta sola: con un nome fisso due caricamenti nello stesso istante si pestavano, e uno
      era rifiutato come «non si legge» }
    Prova := 'prova-foto-' + Copy(RandomToken(), 0, 16) + '.jpg';
    Salvata := SaveImage(1, Prova, LATI_FOTO[0], LATI_FOTO[0]);
    DeleteUpload(Prova);
    if Salvata then
    begin
      { l'originale si tiene, ma nessun indirizzo lo serve (ha ancora i dati della fotocamera);
        al negozio vanno le tre misure rifatte da lì, riscritte come JPEG: lo stesso percorso
        di «Rifai le misure» }
      FotoId := Fotografie().Aggiungi(Prodotto.Id);
      Fotografie().ImpostaOriginale(FotoId, NomeOriginale(FotoId, EstensioneFoto(Tipo)));
      Salvata := SaveFile(1, NomeOriginale(FotoId, EstensioneFoto(Tipo))) and RifaiFoto(FotoId);
      if not Salvata then
        TogliFoto(FotoId);
    end;
    if Salvata then
    begin
      Registra('foto.aggiunta', Prodotto.Nome, '');
      Flash('avviso', 'Foto aggiunta.');
    end
    else
      Flash('avviso', 'La foto non si legge o è troppo grande.');
  end;
  Redirect('/admin/prodotti/' + IntToStr(Prodotto.Id));
end;

procedure TAdminProdottoController.CambiaFoto(Prodotto: TProdotto; const Azione: string);
var
  Posizione, FotoId, Rifatte, Quante: Int;
begin
  Posizione := 0;
  if Length(Form('posizione')) <= 2 then
    Posizione := Numero(Form('posizione'), 0);
  { la foto è quella che il prodotto dell'indirizzo ha in quella posizione: non si tocca altro }
  FotoId := Fotografie().AllaPosizione(Prodotto.Id, Posizione);
  if Azione = 'rigenera' then
  begin
    Rifatte := 0;
    Quante := Fotografie().Quante(Prodotto.Id);
    for Posizione := 1 to Quante do
      if RifaiFoto(Fotografie().AllaPosizione(Prodotto.Id, Posizione)) then
        Rifatte := Rifatte + 1;
    Registra('foto.rifatte', Prodotto.Nome, IntToStr(Rifatte) + ' su ' + IntToStr(Quante));
    if (Quante > 0) and (Rifatte = Quante) then
      Flash('avviso', 'Misure rifatte dagli originali.')
    else
      Flash('avviso', 'Rifatte ' + IntToStr(Rifatte) + ' foto su ' + IntToStr(Quante) + ': per le altre non c’è un originale leggibile.');
  end
  else if FotoId = 0 then
    Flash('avviso', 'Quella foto non c’è più.')
  else if Azione = 'togli-foto' then
  begin
    TogliFoto(FotoId);
    Registra('foto.tolta', Prodotto.Nome, 'posizione ' + IntToStr(Posizione));
    if Fotografie().Quante(Prodotto.Id) = 0 then
      Flash('avviso', 'Foto tolta: tornano quelle disegnate.')
    else
      Flash('avviso', 'Foto tolta.');
  end
  else if Fotografie().Sposta(Prodotto.Id, Posizione, Azione = 'foto-su') then
  begin
    Registra('foto.spostata', Prodotto.Nome, 'dalla posizione ' + IntToStr(Posizione));
    Flash('avviso', 'Foto spostata.');
  end;
  Redirect('/admin/prodotti/' + IntToStr(Prodotto.Id));
end;

end.
