program httpd;

{ Esperimento 3: server fcl-web minimo che risponde «hello» su una porta locale.
  Uso: httpd [porta]   (default 8080, solo 127.0.0.1) }

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cthreads,{$endif}
  SysUtils, httpdefs, httproute, fphttpapp;

procedure Hello(ARequest: TRequest; AResponse: TResponse);
begin
  AResponse.ContentType := 'text/html; charset=utf-8';
  AResponse.Content := '<!DOCTYPE html><title>hello</title><p>hello</p>';
end;

begin
  HTTPRouter.RegisterRoute('/', rmGet, @Hello);
  Application.Address := '127.0.0.1';
  Application.Port := StrToIntDef(ParamStr(1), 8080);
  Application.Threaded := True;
  Application.Initialize;
  Application.Run;
end.
