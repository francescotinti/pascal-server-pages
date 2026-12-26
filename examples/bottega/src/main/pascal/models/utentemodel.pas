{ Chi può entrare nell'area riservata. Alle viste arriva come «Utente»: chi è entrato in questa
  richiesta, con ciò che il suo ruolo gli permette.

  È anche una riga della tabella utenti: come ci sta lo dice il file del sito (<entity
  class="TUtente">), colonna per colonna. Le proprietà della sezione public sono conservate ma
  non mostrate: le viste e il JSON vedono solo le published. }
unit utentemodel;

interface

uses
  DateUtils, pspbean;

type
  TUtente = class(TPspBean)
  private
    FId, FVersione: Int;
    FNome, FRuolo, FImpronta, FEmail: string;
    { la data zero (anno 0) se non c'è: chi non è mai entrato }
    FCreato, FUltimoAccesso: TDateTime;
    FAttivo, FPermesso: Boolean;
  public
    procedure Svuota;
    { l'impronta della parola d'ordine: mai pubblicata, le viste non la vedono }
    property Impronta: string read FImpronta write FImpronta;
    property Attivo: Boolean read FAttivo write FAttivo;
    { vero se il suo ruolo ammette l'indirizzo di questa richiesta: lo decide la guardia }
    property Permesso: Boolean read FPermesso write FPermesso;
    property Creato: TDateTime read FCreato write FCreato;
    property UltimoAccesso: TDateTime read FUltimoAccesso write FUltimoAccesso;
    { cresce a ogni cambio di parola: una sessione aperta con un numero diverso non vale più }
    property Versione: Int read FVersione write FVersione;
  published
    { Zona è un pezzo dell'area riservata: ordini, prodotti, utenti. }
    function Puo(const Zona: string): Boolean;
    property Id: Int read FId write FId;
    property Nome: string read FNome write FNome;
    property Ruolo: string read FRuolo write FRuolo;
    { dove mandargli il collegamento per una parola nuova; '' se non l'ha dato }
    property Email: string read FEmail write FEmail;
  end;

implementation

uses
  modelbase;

procedure TUtente.Svuota;
begin
  FId := 0;
  FNome := '';
  FRuolo := '';
  FImpronta := '';
  FEmail := '';
  FVersione := 0;
  FAttivo := False;
  FPermesso := False;
end;

function TUtente.Puo(const Zona: string): Boolean;
begin
  Result := (FId > 0) and RuoloPuo(FRuolo, Zona);
end;

end.
