{ I prodotti nell'area riservata: una classe, un'azione per indirizzo e metodo (context.xml).
  GET /admin/prodotti: l'elenco, anche di ciò che è fuori vendita (Elenco); POST rifà le misure di
  tutte le foto (Rigenera). GET /admin/prodotti/nuovo: il modulo vuoto (Nuovo); POST lo crea (Crea).
  GET /admin/prodotti/(id): il modulo di un prodotto (Scheda); POST lo salva oppure (campo azione)
  aggiunge, toglie, sposta o rifà le sue foto (Cambia). I campi del modulo arrivano alle azioni
  come un oggetto, TDatiProdotto, che dichiara anche le loro regole (Rules). }
unit adminprodotticontroller;

interface

uses
  pspbean, pspform, psprules, basecontroller, admincontroller, prodottomodel, schedatecnicadao;

type
  { I campi del modulo di un prodotto, così come li scrive chi lo compila: il motore la riempie
    dalla richiesta e la passa alle azioni. Deriva da TPspRequestData: ogni sua proprietà la
    decide chi invia, quindi qui c'è solo ciò che il modulo mostra (non il numero del prodotto,
    che viene dall'indirizzo, né l'indirizzo pubblico, che si calcola). Prezzo, giacenza e peso
    sono testi: se sono scritti male il modulo torna con l'errore accanto al campo, e questo lo
    fa TPspForm; un Int qui darebbe una pagina d'errore al primo refuso. }
  TDatiProdotto = class(TPspRequestData)
  private
    FNome, FDescrizione, FCategoria, FPrezzo, FGiacenza, FPeso, FColore, FCaratteristiche, FEtichette: string;
    FInVendita: Boolean;
  public
    { Le regole dei campi, dichiarate una volta: Modulo.Validate(Dati) le applica, e la vista ne
      ricava etichette, obbligo e lunghezze (Modulo.Input). Il file del sito le può cambiare
      campo per campo senza ricompilare, con le regole di questa classe (context.xml). }
    procedure Rules(Into: TPspRuleSet); override;
  published
    property Nome: string read FNome write FNome;
    property Descrizione: string read FDescrizione write FDescrizione;
    property Categoria: string read FCategoria write FCategoria;
    property Prezzo: string read FPrezzo write FPrezzo;
    property Giacenza: string read FGiacenza write FGiacenza;
    property Peso: string read FPeso write FPeso;
    property Colore: string read FColore write FColore;
    property Caratteristiche: string read FCaratteristiche write FCaratteristiche;
    property Etichette: string read FEtichette write FEtichette;
    { il campo del modulo si chiama in_vendita: la proprietà porta lo stesso nome }
    property In_Vendita: Boolean read FInVendita write FInVendita;
  end;

  TAdminProdottiController = class(TAdminController)
  private
    FSchedeTecniche: TSchedaTecnicaDao;
    { ciò che ScriviNuovo e ScriviModifiche devono scrivere: la transazione chiama un metodo senza parametri }
    FNumero, FCentesimi, FGiacenza, FPesoG, FCategoriaId: Int;
    procedure ScriviNuovo;
    procedure ScriviModifiche;
    procedure ScriviSchedaTecnica;
    { Le foto caricate quando ogni prodotto ne aveva una sola: le mette nella tabella delle foto. }
    procedure ConvertiFotoVecchie;
    function Modulo: TPspForm;
    { Quel prodotto, messo anche nella scheda per la vista; nil (e 404) se non c'è. }
    function Carica(Id: Int): TProdotto;
    { Mette i campi nel modulo e li controlla; falso se qualcosa non va (gli errori sono nel modulo). }
    function Controlla(Dati: TDatiProdotto; var Centesimi, Giacenza, PesoG, CategoriaId: Int): Boolean;
    { Quante foto ha e le misure dei loro originali, per la vista. }
    procedure DescriviFoto(Prodotto: TProdotto);
    procedure MostraModulo(Prodotto: TProdotto);
    procedure Salva(Prodotto: TProdotto; Dati: TDatiProdotto);
    procedure AggiungiFoto(Prodotto: TProdotto);
    procedure CambiaFoto(Prodotto: TProdotto; const Azione: string);
  published
    { il DAO delle caratteristiche: lo mette qui il motore, come gli altri (context.xml) }
    property SchedeTecniche: TSchedaTecnicaDao read FSchedeTecniche write FSchedeTecniche;
    { il DAO dell'elenco: le righe dei prodotti con la loro categoria }
    procedure Elenco(Continua: Int);
    procedure Rigenera(const Azione: string; Da: Int);
    procedure Nuovo;
    procedure Crea(Dati: TDatiProdotto);
    procedure Scheda(Id: Int);
    procedure Cambia(Id: Int; const Azione: string; Dati: TDatiProdotto);
  end;

implementation

uses
  sitomodel, SysUtils, DateUtils, Generics.Collections, psputil, psptable, adminconfig, modelbase, elencomodel, schedamodel, categoriamodel;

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
  Ultimo := Prodotti.UltimoId();
  for ProdottoId := 1 to Ultimo do
    for Indice := 0 to High(ESTENSIONI_FOTO) do
    begin
      Vecchio := NomeOriginaleVecchio(ProdottoId, ESTENSIONI_FOTO[Indice]);
      if not UploadExists(Vecchio) or Fotografie.UsaOriginale(Vecchio) then
        Continue;
      if InstantNow().ToUnixMillis() - Inizio > TEMPO_MS then
      begin
        { troppe per una richiesta sola: la prossima apertura dell'elenco continua }
        RimettiRicercaFotoVecchie();
        Exit;
      end;
      { l'originale resta col suo nome; le misure si rifanno con i nomi nuovi }
      FotoId := Fotografie.Aggiungi(ProdottoId);
      Fotografie.ImpostaOriginale(FotoId, Vecchio);
      if RifaiFoto(FotoId) then
        for Taglia := 0 to High(TAGLIE_FOTO) do
          DeleteUpload(NomeFotoVecchia(ProdottoId, TAGLIE_FOTO[Taglia]))
      else
        Fotografie.Togli(FotoId);
    end;
end;

procedure TAdminProdottiController.Elenco(Continua: Int);
var
  Tabella: TPspTable;
  Trovati: TList<TPspBean>;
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
  { il DAO generico: conta, ordina (anche per categoria, attraverso il legame) e legge la pagina
    con la categoria di ogni prodotto, senza SQL scritto }
  Trovati := TList<TPspBean>.Create();
  Prodotti.PerTabella(Tabella, Trovati);
  for Indice := 0 to Trovati.Count - 1 do
  begin
    Prodotto := TProdotto(Trovati[Indice]);
    Riga := Tabella.AddRow();
    Tabella.SetCell(Riga, 'nome', Prodotto.Nome);
    { il nome della categoria legata; vuoto per un prodotto senza categoria }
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
  if Continua < 1 then
    Continua := 1;
  Modulo().SetValue('da', IntToStr(Continua));
  Mostra('Prodotti', 'admin/prodotti');
end;

{ Rifà le misure di tutte le foto dai loro originali, per quando cambiano misure o ritaglio.
  Lavora per al più due secondi alla volta (una richiesta ha un tempo massimo): se non ha finito,
  la pagina propone di continuare dalla foto a cui è arrivata. }
procedure TAdminProdottiController.Rigenera(const Azione: string; Da: Int);
var
  Inizio: Int64;
  FotoId, Ultima, Rifatte, NonLette: Int;
begin
  if Azione <> 'rigenera' then
  begin
    Redirect('/admin/prodotti');
    Exit;
  end;
  Inizio := InstantNow().ToUnixMillis();
  Ultima := Fotografie.UltimoId();
  Rifatte := 0;
  NonLette := 0;
  FotoId := Da;
  if FotoId < 1 then
    FotoId := 1;
  while (FotoId <= Ultima) and (InstantNow().ToUnixMillis() - Inizio < TEMPO_MS) do
  begin
    if Fotografie.Originale(FotoId) <> '' then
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

function TAdminProdottiController.Modulo: TPspForm;
begin
  Result := TPspForm(Bean('Modulo'));
end;

function TAdminProdottiController.Carica(Id: Int): TProdotto;
begin
  Result := Prodotti.PerAmministrazione(Id);
  if Result = nil then
    NonTrovata()
  else
    { la scheda tiene il prodotto e lo libera a fine richiesta }
    TScheda(Bean('Scheda')).Imposta(Result);
end;

procedure TAdminProdottiController.DescriviFoto(Prodotto: TProdotto);
var
  Scheda: TScheda;
  Posizione: Int;
  Originale: string;
begin
  Scheda := TScheda(Bean('Scheda'));
  Scheda.QuanteFoto := Fotografie.Quante(Prodotto.Id);
  for Posizione := 1 to Scheda.QuanteFoto do
  begin
    Originale := Fotografie.Originale(Fotografie.AllaPosizione(Prodotto.Id, Posizione));
    if (Originale <> '') and UploadExists(Originale) then
      Modulo().SetValue('originale-' + IntToStr(Posizione), IntToStr(UploadImageWidth(Originale)) + ' × ' + IntToStr(UploadImageHeight(Originale)) + ' punti');
  end;
end;

procedure TAdminProdottiController.MostraModulo(Prodotto: TProdotto);
var
  Testata: TSito;
  Indice: Int;
begin
  { le regole per disegnare le caselle (anche quando il modulo non è stato inviato) e le voci
    dell'elenco delle categorie, che la vista scrive con Modulo.Select('categoria') }
  Modulo().Prepare(TDatiProdotto.Create());
  Testata := Sito();
  if Testata.Categorie = 0 then
    Categorie.Carica(Testata);
  for Indice := 0 to Testata.Categorie - 1 do
    Modulo().AddOption('categoria', IntToStr(Testata.Categoria(Indice).Id), Testata.Categoria(Indice).Nome);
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

procedure TAdminProdottiController.Nuovo;
begin
  Modulo().SetValue('giacenza', '0');
  Modulo().SetValue('peso', '0');
  Modulo().SetValue('colore', '#888888');
  MostraModulo(nil);
end;

procedure TAdminProdottiController.Scheda(Id: Int);
var
  Prodotto: TProdotto;
begin
  Prodotto := Carica(Id);
  if Prodotto = nil then
    Exit;
  Modulo().SetValue('nome', Prodotto.Nome);
  Modulo().SetValue('descrizione', Prodotto.Descrizione);
  Modulo().SetValue('categoria', IntToStr(Prodotto.CategoriaId));
  Modulo().SetValue('prezzo', EuroSemplice(Prodotto.Prezzo));
  Modulo().SetValue('giacenza', IntToStr(Prodotto.Giacenza));
  Modulo().SetValue('peso', IntToStr(Prodotto.PesoG));
  Modulo().SetValue('colore', Prodotto.Colore);
  Modulo().SetValue('caratteristiche', SchedeTecniche.Testo(Prodotto.Id));
  Modulo().SetValue('etichette', SchedeTecniche.TestoEtichette(Prodotto.Id));
  Modulo().SetValue('in_vendita', IntToStr(Ord(Prodotto.InVendita)));
  MostraModulo(Prodotto);
end;

procedure TAdminProdottiController.Cambia(Id: Int; const Azione: string; Dati: TDatiProdotto);
var
  Prodotto: TProdotto;
begin
  Prodotto := Carica(Id);
  if Prodotto = nil then
    Exit;
  if Azione = 'foto' then
    AggiungiFoto(Prodotto)
  else if (Azione = 'togli-foto') or (Azione = 'foto-su') or (Azione = 'foto-giu') or (Azione = 'rigenera') then
    CambiaFoto(Prodotto, Azione)
  else
    Salva(Prodotto, Dati);
end;

const
  PREZZO_SBAGLIATO = 'Scrivi un prezzo, per esempio 12,50.';

procedure TDatiProdotto.Rules(Into: TPspRuleSet);
begin
  Into.SetLabel('nome', 'Nome');
  Into.Required('nome', 'Scrivi il nome.');
  Into.MaxLength('nome', 120, 'Al massimo 120 caratteri.');
  Into.SetLabel('categoria', 'Categoria');
  Into.Required('categoria', 'Scegli una categoria.');
  Into.Range('categoria', 'integer', '1', '999999999', 'Scegli una categoria.');
  Into.SetLabel('descrizione', 'Descrizione');
  Into.MaxLength('descrizione', 1000, 'Al massimo 1000 caratteri.');
  Into.SetLabel('prezzo', 'Prezzo di listino, in euro');
  Into.Required('prezzo', PREZZO_SBAGLIATO);
  Into.Range('prezzo', 'currency', '0.01', '999999.99', PREZZO_SBAGLIATO);
  Into.SetLabel('giacenza', 'Disponibili');
  Into.Required('giacenza', 'Un numero da 0 a 99999.');
  Into.Range('giacenza', 'integer', '0', '99999', 'Un numero da 0 a 99999.');
  Into.SetLabel('peso', 'Peso in grammi (per la spedizione)');
  Into.Required('peso', 'Il peso in grammi, da 0 a 999999.');
  Into.Range('peso', 'integer', '0', '999999', 'Il peso in grammi, da 0 a 999999.');
  Into.SetLabel('colore', 'Colore della foto disegnata');
  Into.Required('colore', 'Un colore come #a0522d.');
  Into.Pattern('colore', '#[0-9a-fA-F]{6}', 'Un colore come #a0522d.');
  { un campo senza controlli va nominato lo stesso: Validate prende dalla richiesta solo questi }
  Into.SetLabel('caratteristiche', 'Caratteristiche, una per riga (Materiale: ferro)');
  Into.MaxLength('caratteristiche', 2000, 'Al massimo 2000 caratteri.');
  Into.SetLabel('etichette', 'Etichette, separate da virgole (regalo, fatto a mano)');
  Into.MaxLength('etichette', 200, 'Al massimo 200 caratteri.');
  Into.SetLabel('in_vendita', 'In vendita');
  Into.Accept('in_vendita');
end;

function TAdminProdottiController.Controlla(Dati: TDatiProdotto; var Centesimi, Giacenza, PesoG, CategoriaId: Int): Boolean;
var
  Campi: TPspForm;
  Categoria: TCategoria;
begin
  { dal modulo dipendono la vista (i valori da riscrivere, gli errori accanto ai campi) e i controlli }
  Campi := Modulo();
  { prende dalla richiesta i campi che le regole nominano e li controlla: obbligo, lunghezze,
    numeri coi loro limiti, il prezzo come importo, il colore con la sua forma }
  Campi.Validate(Dati);
  { la spunta: la casella del modulo manda «on», uno script può mandare 1; il resto del controller guarda '1' }
  if (Campi.Value('in_vendita') = '1') or (LowerCase(Campi.Value('in_vendita')) = 'on') or (LowerCase(Campi.Value('in_vendita')) = 'true') then
    Campi.SetValue('in_vendita', '1')
  else
    Campi.SetValue('in_vendita', '');
  { i valori in forma canonica (Clean): «€ 12,5» è diventato 12.50, « 5 » è 5 }
  Centesimi := 0;
  Giacenza := 0;
  PesoG := 0;
  CategoriaId := 0;
  if Campi.Valid() then
  begin
    if not EuroInCentesimi(Campi.Clean('prezzo'), Centesimi) then
      Campi.Reject('prezzo', PREZZO_SBAGLIATO);
    Giacenza := Numero(Campi.Clean('giacenza'), 0);
    PesoG := Numero(Campi.Clean('peso'), 0);
    CategoriaId := Numero(Campi.Clean('categoria'), 0);
  end;
  { che la categoria esista lo sa solo la base di dati: non è una regola del campo }
  Categoria := TCategoria.Create();
  if (Campi.Error('categoria') = '') and not Categorie.Trova(Numero(Campi.Clean('categoria'), 0), Categoria) then
    Campi.Reject('categoria', 'Scegli una categoria.');
  Result := Campi.Valid();
end;

{ Dentro la transazione di Insieme: ogni DAO apre la sua, che si unisce a questa. }
procedure TAdminProdottiController.ScriviNuovo;
begin
  FNumero := Prodotti.Crea(Modulo().Value('nome'), Modulo().Value('descrizione'), PspUrlSlug(Modulo().Value('nome')),
    LowerCase(Modulo().Value('colore')), FCategoriaId, FCentesimi, FGiacenza, FPesoG);
  ScriviSchedaTecnica();
end;

procedure TAdminProdottiController.ScriviModifiche;
begin
  Prodotti.Aggiorna(FNumero, Modulo().Value('nome'), Modulo().Value('descrizione'), LowerCase(Modulo().Value('colore')),
    FCategoriaId, FCentesimi, FGiacenza, FPesoG, Modulo().Value('in_vendita') = '1');
  ScriviSchedaTecnica();
end;

procedure TAdminProdottiController.ScriviSchedaTecnica;
begin
  { le caratteristiche solo se il modulo le portava: chi salva senza quel campo non le cancella }
  if Form('con_caratteristiche') = '1' then
    SchedeTecniche.Scrivi(FNumero, Modulo().Value('caratteristiche'));
  { lo stesso per le etichette }
  if Form('con_etichette') = '1' then
    SchedeTecniche.ScriviEtichette(FNumero, Modulo().Value('etichette'));
end;

procedure TAdminProdottiController.Crea(Dati: TDatiProdotto);
var
  Centesimi, Giacenza, PesoG, CategoriaId, Id: Int;
begin
  if not Controlla(Dati, Centesimi, Giacenza, PesoG, CategoriaId) then
  begin
    MostraModulo(nil);
    Exit;
  end;
  FCentesimi := Centesimi;
  FGiacenza := Giacenza;
  FPesoG := PesoG;
  FCategoriaId := CategoriaId;
  { il prodotto, le sue caratteristiche e le sue etichette: tutto o niente }
  Prodotti.Insieme(@ScriviNuovo);
  Id := FNumero;
  Registra('prodotto.creato', Modulo().Value('nome'), 'numero ' + IntToStr(Id));
  Flash('avviso', 'Prodotto creato, ancora fuori vendita: aggiungi le foto, poi mettilo in vendita.');
  Redirect('/admin/prodotti/' + IntToStr(Id));
end;

procedure TAdminProdottiController.Salva(Prodotto: TProdotto; Dati: TDatiProdotto);
var
  Centesimi, Giacenza, PesoG, CategoriaId: Int;
  EraInVendita: Boolean;
begin
  if not Controlla(Dati, Centesimi, Giacenza, PesoG, CategoriaId) then
  begin
    MostraModulo(Prodotto);
    Exit;
  end;
  { com'era prima di salvare: Prodotto è l'oggetto seguito dalla sessione, lo stesso che il DAO
    cambia (in Hibernate: una sola istanza per riga), e dopo Aggiorna dice già il valore nuovo }
  EraInVendita := Prodotto.InVendita;
  FCentesimi := Centesimi;
  FGiacenza := Giacenza;
  FPesoG := PesoG;
  FCategoriaId := CategoriaId;
  FNumero := Prodotto.Id;
  { il prodotto, le sue caratteristiche e le sue etichette: tutto o niente }
  Prodotti.Insieme(@ScriviModifiche);
  if EraInVendita and (Modulo().Value('in_vendita') <> '1') then
  begin
    Registra('prodotto.fuori-vendita', Modulo().Value('nome'), '');
    Flash('avviso', 'Prodotto salvato e tolto dalla vendita: il negozio non lo mostra più.');
  end
  else if (not EraInVendita) and (Modulo().Value('in_vendita') = '1') then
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

procedure TAdminProdottiController.AggiungiFoto(Prodotto: TProdotto);
var
  Tipo, Prova: string;
  FotoId: Int;
  Salvata: Boolean;
begin
  Tipo := '';
  if FileCount() = 1 then
    { il tipo vero, dai primi byte del file: quello dichiarato dal browser non conta }
    Tipo := FileKind(1);
  if Fotografie.Quante(Prodotto.Id) >= FOTO_MASSIME then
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
      FotoId := Fotografie.Aggiungi(Prodotto.Id);
      Fotografie.ImpostaOriginale(FotoId, NomeOriginale(FotoId, EstensioneFoto(Tipo)));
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

procedure TAdminProdottiController.CambiaFoto(Prodotto: TProdotto; const Azione: string);
var
  Posizione, FotoId, Rifatte, Quante: Int;
begin
  Posizione := 0;
  if Length(Form('posizione')) <= 2 then
    Posizione := Numero(Form('posizione'), 0);
  { la foto è quella che il prodotto dell'indirizzo ha in quella posizione: non si tocca altro }
  FotoId := Fotografie.AllaPosizione(Prodotto.Id, Posizione);
  if Azione = 'rigenera' then
  begin
    Rifatte := 0;
    Quante := Fotografie.Quante(Prodotto.Id);
    for Posizione := 1 to Quante do
      if RifaiFoto(Fotografie.AllaPosizione(Prodotto.Id, Posizione)) then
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
    if Fotografie.Quante(Prodotto.Id) = 0 then
      Flash('avviso', 'Foto tolta: tornano quelle disegnate.')
    else
      Flash('avviso', 'Foto tolta.');
  end
  else if Fotografie.Sposta(Prodotto.Id, Posizione, Azione = 'foto-su') then
  begin
    Registra('foto.spostata', Prodotto.Nome, 'dalla posizione ' + IntToStr(Posizione));
    Flash('avviso', 'Foto spostata.');
  end;
  Redirect('/admin/prodotti/' + IntToStr(Prodotto.Id));
end;

end.