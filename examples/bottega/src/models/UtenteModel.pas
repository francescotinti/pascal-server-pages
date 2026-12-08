unit UtenteModel;

{ Chi può entrare nell'area riservata. Alle viste arriva come «Utente»: chi è entrato in questa
  richiesta, con ciò che il suo ruolo gli permette. }

{$mode objfpc}{$H+}

interface

uses
  pspbean;

type
  {$M+}
  IUtente = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A20}']
    function Puo(const Zona: string): Boolean;
  end;
  {$M-}

  TUtente = class(TPspBean, IUtente)
  private
    FId, FVersione: Integer;
    FNome, FRuolo, FCreato, FUltimoAccesso, FImpronta, FEmail: string;
    FAttivo, FPermesso: Boolean;
  public
    procedure Svuota;
    { l'impronta della parola d'ordine: mai pubblicata, le viste non la vedono }
    property Impronta: string read FImpronta write FImpronta;
    property Attivo: Boolean read FAttivo write FAttivo;
    { vero se il suo ruolo ammette l'indirizzo di questa richiesta: lo decide la guardia }
    property Permesso: Boolean read FPermesso write FPermesso;
    property Creato: string read FCreato write FCreato;
    property UltimoAccesso: string read FUltimoAccesso write FUltimoAccesso;
    { cresce a ogni cambio di parola: una sessione aperta con un numero diverso non vale più }
    property Versione: Integer read FVersione write FVersione;
  published
    { Zona è un pezzo dell'area riservata: ordini, prodotti, utenti. }
    function Puo(const Zona: string): Boolean;
    property Id: Integer read FId write FId;
    property Nome: string read FNome write FNome;
    property Ruolo: string read FRuolo write FRuolo;
    { dove mandargli il collegamento per una parola nuova; '' se non l'ha dato }
    property Email: string read FEmail write FEmail;
  end;

implementation

uses
  ModelBase;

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
