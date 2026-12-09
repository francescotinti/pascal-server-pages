{ La configurazione del sito: quali oggetti vedono le viste, e quale controller risponde a
  quale indirizzo. Un oggetto o un indirizzo nuovo si aggiunge qui. }
unit siteconfig;

interface

procedure RegisterModels;
procedure RegisterControllers;

implementation

uses
  pspbean, homecontroller, notacontroller;

{ Il nome è quello con cui le viste trovano l'oggetto; la classe si indica per nome (il suo
  collegamento lo scrive il generatore, in scheletrobeans). Una classe che un altro oggetto
  restituisce (AddClass) va registrata prima di chi la nomina. }
procedure RegisterModels;
begin
  PspBeans().AddClass('TNota');
  PspBeans().Add('Pagina', 'TPagina');
  PspBeans().Add('Nota', 'TNota');
  { il modulo è quello del motore: valori scritti ed errori, campo per campo }
  PspBeans().Add('Modulo', 'TPspForm');
end;

{ Fra i modelli vince il primo registrato; un file vero di www/ ha comunque la precedenza. }
procedure RegisterControllers;
begin
  PspBeans().AddController('/', THomeController);
  PspBeans().AddController('/nota/{id}', TNotaController);
end;

end.
