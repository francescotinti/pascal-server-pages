{ Pascal Server Pages su Blaise: il server HTTP. Il suo corpo è in pspdmain.pas.

      pspd --root=CARTELLA [--port=8080] [--max-request=KB] [--max-sessions=N] [--dev]

  Ascolta solo su 127.0.0.1, come la versione per Free Pascal: davanti va un proxy. }
program pspd;

uses
  pspdmain;

begin
  PspRunHttpServer('pspd');
end.
