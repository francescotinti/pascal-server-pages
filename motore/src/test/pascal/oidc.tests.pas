{ I JWT in lettura (pspjwt) e il cliente OpenID Connect (pspoidc), con un fornitore che non esce
  dal programma: le sue risposte sono testi fissi, e i token d'identità sono stati firmati una
  volta da openssl (tools/fornitore_finto.py --vettori), con un orologio fermo a VettoriAdesso.
  Il giro intero, con un fornitore in rete e le firme fatte al momento, lo prova la bottega. }
unit Oidc.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Generics.Collections, Encoding.Base64, Net.Http.Client, pspjwt, pspoidc, psppassword;

type
  TFornitoreDiProva = class(TPspOidcClient)
  public
    Adesso: Int64;
    { le richieste fatte, una per riga: metodo, indirizzo, corpo, autorizzazione }
    Richieste: TList<String>;
    Documento, Chiavi, RispostaToken: string;
    StatoToken: Int;
    Muto: Boolean;
    function Quante(const Pezzo: string): Int;
  protected
    function ClockSeconds: Int64; override;
    function Fetch(const Method, Address, Body, Authorization: string; out Status: Int; out Answer: string): Boolean; override;
  end;

  TOidcTests = class(TTestCase)
  private
    function Fornitore: TFornitoreDiProva;
    function Rifiuto(Client: TPspOidcClient; const Token: string): string;
  published
    procedure Base64ForAddresses;
    procedure ReadingAToken;
    procedure CheckingAnIdentityToken;
    procedure KeysThatChange;
    procedure TheWholeExchange;
    procedure AProviderThatAnswersBadly;
    procedure AgainstAProviderOnTheNetwork;
  end;

implementation

const
  { scritte da tools/fornitore_finto.py --vettori: chiavi nate e buttate lì, firme di openssl }
  VettoriAdesso = 1800000000;
  ChiaveUnoN = 'mLJbh3fHHCjE52BiFmINOJWzERjmF-lFUFxiFYOpcSNQtfmWL_JhZuPuPqh22imEs5cHEEyULvXUbuesOTjLXQ9aR0yVeUOi4_-1'
    + 'PcryDwLNMATaj3zIdUEAryEUEO5VYq3gUO3Y3ZId7vvIXbP0JBsqA7BAFhFm-vXaVDuZ9nhHmJ2PTcBLcOP9651CZSpvkEjDjLe2'
    + 'RKAI_IzsbhMFzAhtHajK7vGqEDrDGsy8nNtTCF2d04ZXCSLJYVTPF_H5_V5qzW8o8tqRK6XUbc3WzleIwfwVDmKczzS_er0HsS1i'
    + 'OwTJ83nUbodVPyeVActD87W2sUx204c6TrFBi_F26w';
  ChiaveDueN = 'sPelIjotI-qgaRomUtQXfFIf-Uou_Peq7WfOqcAs9YLm7bL96alTC6mB7lPCikqC9evOlSNVV5ZYOT40O3R9Kk3CNAAMYMAEhwu0'
    + '3pEwGQyQHlUECVW81WuILUCLq5-o00XLVig7eqP57FzT1LuYIdI-8uBJUDSXNQNrT8LdVPr2pTUoUFu5YSaVW8Jz2LAILdKRmTwR'
    + '_PgSYd0TJ-Mv7VB74Z-74HpZzi_jMGwXNF6NbZr__3MdL72uLf_ZJfcxJOtxGLaZAZG1nDShWLnWvBKddipkg3GJLGLbhOGHUls6'
    + '-UjTlhMpHyhy6wqbRdHorfaGj6vH7B3BcvRVbOAczQ';
  TokenBuono = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1h'
    + 'aWxfdmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxNzk5'
    + 'OTk5OTAwLCJleHAiOjE4MDAwMDM2MDB9.g-rheLUHjTAEg_6cuxfLfr-GLzQ2SPvRe7oeDbWUUwsc-q6aMrSk8smsTFAEdeU5kxI'
    + 'xNHpLQa7-4hWkQz0lRY7EuNDxWX0LRVPvAlXkPan170cRFEJSq0OlGsdC_IH8IP7Ra71Vd1-oAvflgeY9pSZoYAL-1MQVxD1kOaU'
    + 'nqfW8htXGH6DatuigOrcB2rspPvqAIDaFh2gPZJzY0WR0ELBh-Cv2UKuL88cT1lHKE3675UAYSJb3IMpNFqkG01M5wIOLb1sHP5y'
    + 'R2shkgp1WSx91elJeDQlUnsD9zbskaHzpbMBwvuQNp06LBMO26OVUILSDQ_8pCWGCGHl7PXr08w';
  TokenDueDestinatari = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjpbImFsdHJvLXNpdG8iLCJzaXRvLWRpLXByb3ZhIl0sInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4'
    + 'YW1wbGUuY29tIiwiZW1haWxfdmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXBy'
    + 'b3ZhIiwiaWF0IjoxNzk5OTk5OTAwLCJleHAiOjE4MDAwMDM2MDAsImF6cCI6InNpdG8tZGktcHJvdmEifQ.eB1ipUXAKUI7w4M1O'
    + 'R24IDykRksRjM6G0zwX46qsCCNc_4_UpKS5QtPUJzMZMkP5r-Yz7_M_epfYGp-80YcCEJt-S5kHcXZAEk1uhtDFRFnzz0QMsbPta'
    + 'd859r4hssM0pJrYLwUmBPezjLFiKvcTB3mFiFRYaeTk7yJLRfo8C2DBWIx2yo8sZNVNLJdl74ab1h3ASYFbynPD5QNdmsdK7yb7f'
    + 'Gqtq_iCXq2iB6Wx64Z8C_3UC20lcy1mmkrrXoVsvJNp9DmtUoz9nAoC1KsZb78BhBwIoPqa1fvJ4GSR9HQs98c57FMz1hOuBUTnH'
    + 'bhV6qE-Sg4eMNbBdo82iJM65g';
  TokenDueDestinatariSenzaAzp = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjpbImFsdHJvLXNpdG8iLCJzaXRvLWRpLXByb3ZhIl0sInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4'
    + 'YW1wbGUuY29tIiwiZW1haWxfdmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXBy'
    + 'b3ZhIiwiaWF0IjoxNzk5OTk5OTAwLCJleHAiOjE4MDAwMDM2MDB9.UeONKPTyz-FFz3m5sJuBFbaKeqI-WvBPb4MObj1ZFJ6ncJF'
    + 'WKwMoKNmsKxn98lJ9eGJXOX-SYezhqqkK4O2MrGgfsMS1jXHdJOE70XPZ6n3wFekk4UW6-6gQjAuDvpKcP6VXBuoIhhAKra4RuBo'
    + 'PEkQ6nF59w6-0SC6QsZInzl00lJYHRuxqpVtmBHys25x8YtRvy47_pQbOsWZb6Sepe9bHzai6ALv8yovG-lmXAtt0JxjmsIdUMZM'
    + 'iTP5mg3gVO5AqpWXwC3gA1wmw5c7IkvratmsbX8BvPswHoFB3c9eEBy0n8y4s05d20IJJT3zEIpvHW9Pf57Wjk0SJqlbuIA';
  TokenAzpDiUnAltro = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1h'
    + 'aWxfdmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxNzk5'
    + 'OTk5OTAwLCJleHAiOjE4MDAwMDM2MDAsImF6cCI6ImFsdHJvLXNpdG8ifQ.GuX9RJ5YK096vzsPUkMNqbgFcg18_wHd4gsg_Bfyx'
    + 'JIFEQcRa6y9k8ICug3h0CT9NTOkduH5HuT6op0BOpQNweT_ePj-tR9efoKBE0ysLlQC1CVeMZtv_w7uv8Zv4yWKfYDfLLMdfSZHN'
    + 'vCcEX3jdOqKQUIW0u7e1aa4hUV80hzkwr3yfGuk9_Z8GfHf7n12RIZr8MuQPYYoXZmbzUVTenWrw_r0NA24JHknFfXLtZgCu7lt2'
    + '7ql1RrYbfWKtMLPn_W3UXpAdrBgeVu21EyVPMnYGV-j4Snk35icveDkorRxZG70LA6H49WNP7c7f6bmqMvBA7e4ZcLSgxhhMWa06'
    + 'g';
  TokenAltroDestinatario = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoiYWx0cm8tc2l0byIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1haWxf'
    + 'dmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxNzk5OTk5'
    + 'OTAwLCJleHAiOjE4MDAwMDM2MDB9.R5J23FT1nQRuakDUhpO7aqEETXydujlbx4Z83uINgLRPHthMR84R2aYqEZge1pjY2vqOQbc'
    + 'HSMLK-St6Us9T4TtagXI2nc5Zl1Kms5Crtd1QZF6IRy7LK-9tSU61CAWTLrp1SBxRtHCqOtbdqFaGdHGbBDeXrTgE4uSlaE2SnhB'
    + 'j6UVT4daq96yq5R3D9oyQT01_XyoSstSXEqrpqrY1U4uwokgRe4gtUBAPcSNBkvA9YveWJxZ1FYDZZy6Ux1nODEA25syNE2Z3HPo'
    + 'JnsFo4TwRWqWQDDfG-MJ8zQiTFLvZB4nv_RQf4XA-7lZ0ISB1iKYtgrTQRcl69jzImoAMFw';
  TokenAltroEmittente = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2FsdHJvLmV4YW1wbGUi'
    + 'LCJhdWQiOiJzaXRvLWRpLXByb3ZhIiwic3ViIjoidXRlbnRlLTQyIiwiZW1haWwiOiJhZGFAZXhhbXBsZS5jb20iLCJlbWFpbF92'
    + 'ZXJpZmllZCI6dHJ1ZSwibmFtZSI6IkFkYSBMb3ZlbGFjZSIsIm5vbmNlIjoibm9uY2UtZGktcHJvdmEiLCJpYXQiOjE3OTk5OTk5'
    + 'MDAsImV4cCI6MTgwMDAwMzYwMH0.fhjjD4BIb_sM3KUD7WTqPu1Mt9ApjFFVXJrlzQnzV0CW7AkcxCcA4IzTJVxRKzoEqkrn8Yrl'
    + 'ZJmTE0qSzIf9zR4MS5DPz7Nm3pMqxYpiUGZwJA8hok4sqX0Ytp-kI8Fok4lPBK-yHv5_W_XrpBZYDAsDH3Q_3NHSCWZDa1je122L'
    + 'njc_XOFCSYEcbOXitUQjDCZ_qAN8kYFhPTWfvN9w6uuVsBBj7DIgYNLAueBNM90meYqbd_q3oba2MGuNehP7icXCq1l1jBt47NVe'
    + 'K08aCcpuSn9hQR7ROVBDLmlqXtRLvCKMT_AHbLNVOmhQ5kMqwu-T3x25eQQVv14F0KuMzw';
  TokenScaduto = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1h'
    + 'aWxfdmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxNzk5'
    + 'OTk5OTAwLCJleHAiOjE3OTk5OTkwMDB9.PEKuyomMt8zSlYPWTsIVc0yGwdiAnSRW3lvqhncrOuLSNhl7ZOhNETsqWjA3Q9wRZYm'
    + 'uPc6ZW1bMKQRqH5VOigLYGhO-vPxFUCgksXOpG-zvZ9602vyB9h87DGVFw2YgSO71yXejbEjBlarOUiyAAjoMGJcicWcGPgXgNVr'
    + 'TYozaxbmjzpgEIa85p3SZGvuSbbNawTDtH09hrM0juOm7_6BlGFc-hnGS2ZCgCZby0NdUaFdT2YdJ3uA7qTK2_9ZD69kHofnkULz'
    + 'MBLscNne9JfOZUUtZ9nQINF2MwOEqZzcKJ41Mcy_aCto7Y96VLgQ_mIx6OvXSgBmCuhurd-qj8Q';
  TokenSenzaScadenza = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1h'
    + 'aWxfdmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxNzk5'
    + 'OTk5OTAwfQ.hud4Gok9139vi_bpEteBcXyKsn9cDM-e-Dmd8EZGkeTxCTHDGR4OkjZifVAKsaGX0WFqiw9BPymZLCcU6KA-y1grc'
    + 'hMySE6IcjjLBRo6FcVB54n_rtA6RhlkKomKXpN3EKtPU759YimOI4esgJy6hqdfjqpY43V6LgEtgqIdIRbMKxw5RHv68Mwe2M_lP'
    + 'YH3M-507t7rPfPdzpNPDJgPOqX4rAKdB3U0MC0y_lkMpBhtLlKs2NPb7BNbFaHQkcNjYcvyxcUMk9ui-TyvHsXUS2LmPjEfzVmni'
    + 'pVgwlk6HESroqBUYCSfKO1s2J0jVcFFhNN2OtUKm7jBRhFgNdQrwQ';
  TokenDataFutura = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1h'
    + 'aWxfdmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxODAw'
    + 'MDAxMDAwLCJleHAiOjE4MDAwMDM2MDB9.VZXNyaJqDBA-IY_usi_pDL6foGNh0Muu-wpgrSi3hrT4p78ZJ4GPlMTU7TOYBC5Wg9d'
    + 'Sj730CrqBv3ju2UmBOq3OBBPysd-Z9xkBVrlAs1niaVtvo9xB4bp1fX38SMdmcI0RYqz_pRGBmOUlJDCvJRVI7URMhvpXgt5UkRk'
    + 'twe626qu808bTxzT7Vy0_-6C-ZlYYTo2ixJ_FrOKq65YuTFkDTSddX7G997lGS0WZ-Lj0eKlMJtSRl_MXipKQAGbbeGtSkNL_c-t'
    + '4PkteJRR8CwbvkBOtXcOhlVGidbtJbTpq9RYrvBQxOvl9Y4fy5hWHAUOPMZuQ2c-yvc7wb42LPw';
  TokenNonAncoraValido = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1h'
    + 'aWxfdmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxNzk5'
    + 'OTk5OTAwLCJleHAiOjE4MDAwMDM2MDAsIm5iZiI6MTgwMDAwMTAwMH0.VjzX9U5eUy9vxLarGb1FQ2ix0HLTlTd26-g9MstSRn3C'
    + '2RlCrql6Egdgh6PdfeE0ITVwuDG5SsLXeHdtJj-DYHgZdJR9AfGaSQDffQdrBwe553UimN6jWrdssOKmEJC11y2wRqjL1xX8loT1'
    + '6YmIX8uSHBmjxDztcp9tCBj0yJzp0aBxgOSEfvYbRtptxa7ekJCYie8TDoYYcYsXS91CAhmoDgdfzckQzCXeMC9QagozUzejD0qy'
    + '2EK_95y_u57OJPPlUPak5BN9JN-rPh7XaryV6MTSk3ijERmeLsntRVOKok9x25G9kRKD_Syp8CwHLHXKFnkY9--6A8zlOTMduA';
  TokenAltroNonce = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1h'
    + 'aWxfdmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6InVuLWFsdHJvIiwiaWF0IjoxNzk5OTk5OTAw'
    + 'LCJleHAiOjE4MDAwMDM2MDB9.iLe-Ap47tk0rmYJNNQK2RljAoLvLOy08PMD8PH-U9SIbXEugrJDqV1qZVCb3J4yQy3rhjfNtwWZ'
    + '7nwUmn9jlZ58quP9uSJyAK55yXOszYEqPPMk24-5sRiPeFHiDJHiMxY12Z3obIpMza91R3PUgEM46pPto-070X-tjP5XfCbKtKfI'
    + 'LeAfEXUjI5RX83vhSC7m7S5jfyVBiGi3rjodQvysWrXcK4VLFL-4JmU0aQ2YFxjuB2g8bi8Jcoj20BKj0BLbu5qMA746ns-v-Xv5'
    + 'kDDkxhwHmtKzcGgweeX0TN-wg3kNkBQYd-5K4lYdzPggaV5n0hl-aH7rx4cFfv3oN5Q';
  TokenSenzaSoggetto = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1haWxfdmVyaWZpZWQiOnRydWUs'
    + 'Im5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxNzk5OTk5OTAwLCJleHAiOjE4MDAw'
    + 'MDM2MDB9.IMnKx4qpCXAV_dzqSW5Y0dfSOtG8oOmB-E5LlxjWBc59Zy0LLDB94IU2k-xkwDIcxtzCDln4P4dtizddLdYtWfIGexm'
    + 'FBSQpBL1_gepksDXCBeCk85xfEjTKXUiMYuCcVnBa94N1FstkVp6_8dR1AY7DuYxWX-0JTbqBXHV7oXCBqU2RjOlmONl1UYkOWL3'
    + 'grWlyeaE8yIe8u2sxmSwpVjGp0J4KbKHrCG9H3FMcOuL3dyyzVOldGrRj0Wc5JRbKZ2hH8uRY9d4LGGBCeIR1inULUMRQVH7vGBo'
    + 'FQe0tOlD7EM2H6g-1soHAEY90mAjli1Dvbyhid4j51EBikZ2alw';
  TokenNonVerificato = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1h'
    + 'aWxfdmVyaWZpZWQiOmZhbHNlLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxNzk5OTk5OTAwLCJleHAiOjE4MDAwMDM2'
    + 'MDB9.gBpuomQr-wJp-dJDvlCnyebLewNKV42n5Gd2cIvX5_3moDAvrH4BzbN8YuNfLw8erNfTdLpKMcM_j9cbwbzS7VWX9-cHsFC'
    + 'H8DN0FX-sS7LgdL6lpDZ-fEHZNUub3HglpVf8LI7kMAqUQULnw-IT2EBKgu-jWzy-EG34qDm6wT6jpEU9ejQl5QdpHv2MfqeoDKG'
    + 'dSpiGUCV7wnBjtzui-Hf4kSCJ12bc7HrL42d3eJcqb1i1u2pbQNXGZghdN8OBCTLSncwE-P0PuqXRan26BQsnIk_Vo_-_o1ECsA4'
    + 'QLLvnYnEGgn-N8lzvWIvfLS80ns8FT3eOkBOa7EnO7nP4tQ';
  TokenVerificatoComeTesto = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1h'
    + 'aWxfdmVyaWZpZWQiOiJ0cnVlIiwibmFtZSI6IkFkYSBMb3ZlbGFjZSIsIm5vbmNlIjoibm9uY2UtZGktcHJvdmEiLCJpYXQiOjE3'
    + 'OTk5OTk5MDAsImV4cCI6MTgwMDAwMzYwMH0.Yc5LFDK_pShef1ctDlOXZIJql9-rtz0QGHA5Wj2n9hKP6qKBTFBzlpOxRCuaG5iF'
    + 'JsADhH1-sAHcHYK_C3mmnUR8HNMstT_beQHEXFRI5DcX00kN0WniD4Dlc8-4RJs2O_MoPwgrsKdluze8kbWJnUySj01FigDNdtR7'
    + 'FBq85nZ6lwY4sSdoLJBEmsQU_KQVgv4ydjw-3ze6azPUcJmgP2k5f--WLwS0CG_QiGPZGLlZqzK33wxD_dUabJzOzm6LmSxrRwE4'
    + 'F98cmlsC3Ilc2GaHTHHlxrEf-wlx1AkPjfHxy1eJD_9XFdvampXiAYfDhXgvPsENLBaCiiTKqaSbcg';
  TokenSenzaFirma = 'eyJhbGciOiJub25lIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFtcGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN1'
    + 'YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1haWxfdmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGEg'
    + 'TG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxNzk5OTk5OTAwLCJleHAiOjE4MDAwMDM2MDB9.AA';
  TokenConSegreto = 'eyJhbGciOiJIUzI1NiIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFtcGxlIiwiYXVkIjoi'
    + 'c2l0by1kaS1wcm92YSIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1haWxfdmVyaWZpZWQi'
    + 'OnRydWUsIm5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxNzk5OTk5OTAwLCJleHAi'
    + 'OjE4MDAwMDM2MDB9.hi_Ia0ZuN2XkbgrrIPMcR4GOstDBoA0Fq60hxYydP7M';
  TokenContenutoCambiato = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoibWFsbG9yeUBleGFtcGxlLmNvbSIs'
    + 'ImVtYWlsX3ZlcmlmaWVkIjp0cnVlLCJuYW1lIjoiQWRhIExvdmVsYWNlIiwibm9uY2UiOiJub25jZS1kaS1wcm92YSIsImlhdCI6'
    + 'MTc5OTk5OTkwMCwiZXhwIjoxODAwMDAzNjAwfQ.g-rheLUHjTAEg_6cuxfLfr-GLzQ2SPvRe7oeDbWUUwsc-q6aMrSk8smsTFAEd'
    + 'eU5kxIxNHpLQa7-4hWkQz0lRY7EuNDxWX0LRVPvAlXkPan170cRFEJSq0OlGsdC_IH8IP7Ra71Vd1-oAvflgeY9pSZoYAL-1MQVx'
    + 'D1kOaUnqfW8htXGH6DatuigOrcB2rspPvqAIDaFh2gPZJzY0WR0ELBh-Cv2UKuL88cT1lHKE3675UAYSJb3IMpNFqkG01M5wIOLb'
    + '1sHP5yR2shkgp1WSx91elJeDQlUnsD9zbskaHzpbMBwvuQNp06LBMO26OVUILSDQ_8pCWGCGHl7PXr08w';
  TokenFirmaDiUnAltro = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0xIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1h'
    + 'aWxfdmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxNzk5'
    + 'OTk5OTAwLCJleHAiOjE4MDAwMDM2MDB9.pZ-im1wzGl6YA0BIx4nfZBxGNnXkuEVvtjIA7NOfswvSxe3GoLOlXvdTIq_h2ktoGkc'
    + '5puAUHdXurwv94rLXTx9CD0yH_CsI6gWrpEo8NbikvZAQqCGnEaOC5PhityNdtMpX7R0P1EkQWdYTDUU1N6SnCr3loebYwFPEXN4'
    + 'dg04PJ_uRztHUlbnHdz2pLrPAxwjJ5ebJUwz3KTEpYnK56aSprHM8h9_SkMxCxowTEUvAIQgu4nWWyd4tGYQARUzNm-Id2FTuBO7'
    + 'PFl4w3-hbq05fjRWR0U_LGEKXla6VNlxa5RmyZcvK7FpdytUO8gX1xoJGF-RDrcLKggvYbqttxA';
  TokenChiaveNuova = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6ImNoaWF2ZS0yIn0.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFt'
    + 'cGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1h'
    + 'aWxfdmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGEgTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxNzk5'
    + 'OTk5OTAwLCJleHAiOjE4MDAwMDM2MDB9.aYE4ar5DRUFXIoDm_R1wfb9Gcf67OUdgicSLzCzcSyjiHnbipzUOmRk9lDVsYIfgJD3'
    + 'UuwTmdc3DYD09uf5IiA2NgT-9wk14_PsCRWUESBkTmAnmARG8-1uAsY5Vk4fM2W6f05gOFZ6EwaPlpBvGaXDjglcoLc81Bf_Jlmt'
    + 'KJ4rBJbL_E-ZCd0McRHnZSiu4C0OgCqiZmG4mbFKkr6xv5Je36TQy2cJ6lI3LZBJe3AHqArrn4tErJYyCNTjb5sQmWnAKgvaw5Cm'
    + 'w1uDV1BrhwyabmWEgs94P-jpjpa5tdchMnelqyYyVPnzI-DnajJJDfG_x6bR-SbgdW7KVFR-sgw';
  TokenSenzaNomeDiChiave = 'eyJhbGciOiJSUzI1NiJ9.eyJpc3MiOiJodHRwczovL2Zvcm5pdG9yZS5leGFtcGxlIiwiYXVkIjoic2l0by1kaS1wcm92YSIsInN'
    + '1YiI6InV0ZW50ZS00MiIsImVtYWlsIjoiYWRhQGV4YW1wbGUuY29tIiwiZW1haWxfdmVyaWZpZWQiOnRydWUsIm5hbWUiOiJBZGE'
    + 'gTG92ZWxhY2UiLCJub25jZSI6Im5vbmNlLWRpLXByb3ZhIiwiaWF0IjoxNzk5OTk5OTAwLCJleHAiOjE4MDAwMDM2MDB9.UfLqWz'
    + 'ObXkbRnNjmf-LcdOJwDOZv_XeGxNJ1-nwbSX2mOwExxZfVKGklbRihnss10enazMnlWZ_BGWQJ_c1Lll66W8K0JsdAKtyWJ8Hk_x'
    + 'q20ZjgIqOW9y25WBT7uEPP1S-sep0Gfw0fvzA-F1Zfv1llLnF5M_qcNu5uwZF7BoJv2EW_BDXZ-Ke5B3_PVVdEKjw_dy1KeU9fuq'
    + 'bTxVOnj9ThBYMkmRCXUnXJC6J_sumz0fH0-4rMh2DhJYl0yAKNtnxaOH900zjv2NBK7zGSUeKo2hXjNLUs5FwRI2Zfgz-i95ztKk'
    + 'wI62QVZyD6YsXEpWVwkKMkEuwuWfM_I5dJfQ';
  DocumentoBuono = '{"issuer":"https://fornitore.example","authorization_endpoint":"https://fornitore.example/entra",'
    + '"token_endpoint":"https://fornitore.example/token","jwks_uri":"https://fornitore.example/chiavi"}';

function UnaChiave(const Nome, Modulo: string): string;
begin
  Result := '{"kty":"RSA","use":"sig","alg":"RS256","kid":"' + Nome + '","n":"' + Modulo + '","e":"AQAB"}';
end;

function TFornitoreDiProva.ClockSeconds: Int64;
begin
  Result := Adesso;
end;

function TFornitoreDiProva.Quante(const Pezzo: string): Int;
var
  Index: Int;
begin
  Result := 0;
  for Index := 0 to Richieste.Count - 1 do
    if Pos(Pezzo, Richieste[Index]) >= 0 then
      Result := Result + 1;
end;

function TFornitoreDiProva.Fetch(const Method, Address, Body, Authorization: string; out Status: Int; out Answer: string): Boolean;
begin
  Richieste.Add(Method + ' ' + Address + ' [' + Body + '] [' + Authorization + ']');
  Status := 200;
  Answer := '';
  Result := not Muto;
  if Muto then
    Exit;
  if Pos('/.well-known/openid-configuration', Address) >= 0 then
    Answer := Documento
  else if Pos('/chiavi', Address) >= 0 then
    Answer := Chiavi
  else if Pos('/token', Address) >= 0 then
  begin
    Status := StatoToken;
    Answer := RispostaToken;
  end
  else
    Status := 404;
end;

function TOidcTests.Fornitore: TFornitoreDiProva;
begin
  Result := TFornitoreDiProva.Create('https://fornitore.example', 'sito-di-prova', 'segreto del sito', 'https://sito.example/accesso/torna');
  Result.Adesso := VettoriAdesso;
  Result.Richieste := TList<String>.Create();
  Result.Documento := DocumentoBuono;
  Result.Chiavi := '{"keys":[' + UnaChiave('chiave-1', ChiaveUnoN) + ']}';
  Result.StatoToken := 200;
  Result.RispostaToken := '{"access_token":"x","token_type":"Bearer","id_token":"' + TokenBuono + '"}';
end;

function TOidcTests.Rifiuto(Client: TPspOidcClient; const Token: string): string;
begin
  Result := 'accettato';
  try
    Client.CheckIdToken(Token, 'nonce-di-prova');
  except
    on Problem: EPspOidc do
      Result := Problem.Message;
  end;
end;

{ RFC 4648, capitolo 10, e l'esempio della RFC 7636 (appendice B) per l'impronta del Verifier. }
procedure TOidcTests.Base64ForAddresses;
var
  Bytes: string;
begin
  AssertEquals('', PspBase64UrlEncode(''));
  AssertEquals('Zg', PspBase64UrlEncode('f'));
  AssertEquals('Zm8', PspBase64UrlEncode('fo'));
  AssertEquals('Zm9v', PspBase64UrlEncode('foo'));
  AssertEquals('Zm9vYmFy', PspBase64UrlEncode('foobar'));
  AssertEquals('-_8', PspBase64UrlEncode(Chr(251) + Chr(255)));
  AssertTrue('foobar', PspBase64UrlDecode('Zm9vYmFy', Bytes) and (Bytes = 'foobar'));
  AssertTrue('fo', PspBase64UrlDecode('Zm8', Bytes) and (Bytes = 'fo'));
  AssertTrue('f', PspBase64UrlDecode('Zg', Bytes) and (Bytes = 'f'));
  AssertTrue('byte alti', PspBase64UrlDecode('-_8', Bytes) and (Length(Bytes) = 2) and (Bytes[0] = 251) and (Bytes[1] = 255));
  AssertTrue('vuoto', PspBase64UrlDecode('', Bytes) and (Bytes = ''));
  AssertTrue('più', not PspBase64UrlDecode('+_8', Bytes));
  AssertTrue('uguale', not PspBase64UrlDecode('Zg==', Bytes));
  AssertTrue('lunghezza impossibile', not PspBase64UrlDecode('Zm9vY', Bytes));
  AssertTrue('spazio', not PspBase64UrlDecode('Zm 8', Bytes));
  AssertEquals('E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM', PspPkceChallenge('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'));
  AssertEquals('a%20b%2Fc%3Fd%3De%26f-g.h_i~j%C3%A8', PspOidcEncode('a b/c?d=e&f-g.h_i~jè'));
end;

procedure TOidcTests.ReadingAToken;
var
  Jwt: TPspJwt;
  Problem, ModuloUno, ModuloDue, Esponente: string;
  Numero: Int64;
begin
  AssertTrue('si legge', PspJwtRead(TokenBuono, Jwt, Problem));
  AssertEquals('', Problem);
  AssertEquals('RS256', Jwt.Algorithm);
  AssertEquals('chiave-1', Jwt.KeyId);
  AssertEquals('ada@example.com', Jwt.Text('email'));
  AssertEquals('', Jwt.Text('manca'));
  AssertEquals('', Jwt.Text('exp'));
  AssertTrue('exp', Jwt.Number('exp', Numero) and (Numero = VettoriAdesso + 3600));
  AssertTrue('numero che manca', not Jwt.Number('manca', Numero));
  AssertTrue('un testo non è un numero', not Jwt.Number('email', Numero));
  AssertTrue('verificato', Jwt.Flag('email_verified'));
  AssertTrue('un testo non è vero', not Jwt.Flag('email'));
  AssertTrue('per chi', Jwt.AudienceHas('sito-di-prova') and not Jwt.AudienceHas('altro-sito') and not Jwt.AudienceHas(''));
  AssertEquals(1, Jwt.AudienceCount());
  AssertEquals(256, Length(Jwt.Signature));
  { la firma: giusta con la chiave di chi ha firmato, e solo con quella }
  AssertTrue('modulo', PspBase64UrlDecode(ChiaveUnoN, ModuloUno) and PspBase64UrlDecode(ChiaveDueN, ModuloDue)
    and PspBase64UrlDecode('AQAB', Esponente));
  AssertTrue('firmato', PspJwtSignedRs256(Jwt, ModuloUno, Esponente));
  AssertTrue('altra chiave', not PspJwtSignedRs256(Jwt, ModuloDue, Esponente));
  AssertTrue('chiave corta', not PspJwtSignedRs256(Jwt, Copy(ModuloUno, 0, 128), Esponente));
  AssertTrue('chiave vuota', not PspJwtSignedRs256(Jwt, '', ''));
  AssertTrue('contenuto cambiato: si legge', PspJwtRead(TokenContenutoCambiato, Jwt, Problem));
  AssertEquals('mallory@example.com', Jwt.Text('email'));
  AssertTrue('contenuto cambiato: la firma non torna', not PspJwtSignedRs256(Jwt, ModuloUno, Esponente));
  AssertTrue('due destinatari', PspJwtRead(TokenDueDestinatari, Jwt, Problem) and (Jwt.AudienceCount() = 2)
    and Jwt.AudienceHas('sito-di-prova') and Jwt.AudienceHas('altro-sito') and not Jwt.AudienceHas('terzo'));
  AssertTrue('verificato come testo', PspJwtRead(TokenVerificatoComeTesto, Jwt, Problem) and Jwt.Flag('email_verified'));
  { senza firma: si legge (alg none), ma nessuna chiave lo firma }
  AssertTrue('senza firma', PspJwtRead(TokenSenzaFirma, Jwt, Problem) and (Jwt.Algorithm = 'none')
    and not PspJwtSignedRs256(Jwt, ModuloUno, Esponente));
  AssertTrue('vuoto', not PspJwtRead('', Jwt, Problem));
  AssertEquals('token vuoto o troppo lungo', Problem);
  AssertTrue('lungo', not PspJwtRead(DupeString('a', PspJwtMaxLength + 1), Jwt, Problem));
  AssertTrue('due pezzi', not PspJwtRead('abc.def', Jwt, Problem));
  AssertEquals('non è un JWT firmato (tre pezzi separati da un punto)', Problem);
  AssertTrue('quattro pezzi', not PspJwtRead('a.b.c.d', Jwt, Problem));
  AssertTrue('firma vuota', not PspJwtRead('abc.def.', Jwt, Problem));
  AssertTrue('pezzo vuoto', not PspJwtRead('abc..def', Jwt, Problem));
  AssertTrue('intestazione', not PspJwtRead('abc.def.ghi', Jwt, Problem));
  AssertEquals('l''intestazione non è JSON in Base64', Problem);
  AssertTrue('contenuto', not PspJwtRead(PspBase64UrlEncode('{"alg":"RS256"}') + '.' + PspBase64UrlEncode('[1]') + '.AAAA', Jwt, Problem));
  AssertEquals('il contenuto non è JSON in Base64', Problem);
  AssertEquals('', Jwt.Text('email'));
  AssertTrue('firma', not PspJwtRead(PspBase64UrlEncode('{"alg":"RS256"}') + '.' + PspBase64UrlEncode('{}') + '.A+', Jwt, Problem));
  AssertEquals('la firma non è Base64', Problem);
end;

procedure TOidcTests.CheckingAnIdentityToken;
var
  Client: TFornitoreDiProva;
  Claims: TPspOidcClaims;
begin
  Client := Fornitore();
  Claims := Client.CheckIdToken(TokenBuono, 'nonce-di-prova');
  AssertEquals('https://fornitore.example|utente-42|ada@example.com|Ada Lovelace',
    Claims.Issuer + '|' + Claims.Subject + '|' + Claims.Email + '|' + Claims.Name);
  AssertTrue('verificato', Claims.EmailVerified);
  Claims := Client.CheckIdToken(TokenNonVerificato, 'nonce-di-prova');
  AssertTrue('non verificato', (Claims.Email = 'ada@example.com') and not Claims.EmailVerified and (Claims.Name = ''));
  AssertTrue('verificato come testo', Client.CheckIdToken(TokenVerificatoComeTesto, 'nonce-di-prova').EmailVerified);
  AssertEquals('accettato', Rifiuto(Client, TokenDueDestinatari));
  AssertEquals('accettato', Rifiuto(Client, TokenSenzaNomeDiChiave));
  AssertEquals('OpenID: token d''identità chiesto da un altro («azp»)', Rifiuto(Client, TokenDueDestinatariSenzaAzp));
  AssertEquals('OpenID: token d''identità chiesto da un altro («azp»)', Rifiuto(Client, TokenAzpDiUnAltro));
  AssertEquals('OpenID: token d''identità non destinato a questo sito', Rifiuto(Client, TokenAltroDestinatario));
  AssertEquals('OpenID: token d''identità di un altro emittente («https://altro.example»)', Rifiuto(Client, TokenAltroEmittente));
  AssertEquals('OpenID: token d''identità scaduto o senza scadenza', Rifiuto(Client, TokenScaduto));
  AssertEquals('OpenID: token d''identità scaduto o senza scadenza', Rifiuto(Client, TokenSenzaScadenza));
  AssertEquals('OpenID: token d''identità senza data o con una data futura', Rifiuto(Client, TokenDataFutura));
  AssertEquals('OpenID: token d''identità non ancora valido', Rifiuto(Client, TokenNonAncoraValido));
  AssertEquals('OpenID: token d''identità con un «nonce» che non è il nostro', Rifiuto(Client, TokenAltroNonce));
  AssertEquals('OpenID: token d''identità senza soggetto', Rifiuto(Client, TokenSenzaSoggetto));
  AssertEquals('OpenID: token d''identità firmato con «none»: si accetta solo RS256', Rifiuto(Client, TokenSenzaFirma));
  AssertEquals('OpenID: token d''identità firmato con «HS256»: si accetta solo RS256', Rifiuto(Client, TokenConSegreto));
  AssertEquals('OpenID: token d''identità: la firma non è del fornitore', Rifiuto(Client, TokenContenutoCambiato));
  AssertEquals('OpenID: token d''identità: la firma non è del fornitore', Rifiuto(Client, TokenFirmaDiUnAltro));
  AssertEquals('OpenID: token d''identità: non è un JWT firmato (tre pezzi separati da un punto)', Rifiuto(Client, 'non-un-token'));
  { il nonce nostro è un altro, o non c'è }
  AssertEquals('accettato', Rifiuto(Client, TokenBuono));
  try
    Client.CheckIdToken(TokenBuono, '');
    Fail('un nonce vuoto non deve passare');
  except
    on Problem: EPspOidc do
      AssertEquals('OpenID: token d''identità con un «nonce» che non è il nostro', Problem.Message);
  end;
  { l'orologio: lo scarto ammesso è un minuto, da una parte e dall'altra }
  Client.Adesso := VettoriAdesso + 3600 + 59;
  AssertEquals('accettato', Rifiuto(Client, TokenBuono));
  Client.Adesso := VettoriAdesso + 3600 + 60;
  AssertEquals('OpenID: token d''identità scaduto o senza scadenza', Rifiuto(Client, TokenBuono));
  Client.Adesso := VettoriAdesso - 100 - 60;
  AssertEquals('accettato', Rifiuto(Client, TokenBuono));
  Client.Adesso := VettoriAdesso - 100 - 61;
  AssertEquals('OpenID: token d''identità senza data o con una data futura', Rifiuto(Client, TokenBuono));
  Client.Adesso := VettoriAdesso;
  Client.Leeway := 2000;
  AssertEquals('accettato', Rifiuto(Client, TokenScaduto));
  { le chiavi lette una volta sola per tutti questi controlli; il documento due, perché
    l'orologio è andato avanti di più di un'ora }
  AssertEquals(2, Client.Quante('/.well-known/openid-configuration'));
  AssertEquals(1, Client.Quante('/chiavi'));
end;

{ Il fornitore cambia chiavi: un token firmato con una chiave che non conosciamo le fa
  rileggere, ma non più di una volta al minuto. }
procedure TOidcTests.KeysThatChange;
var
  Client: TFornitoreDiProva;
begin
  Client := Fornitore();
  AssertEquals('accettato', Rifiuto(Client, TokenBuono));
  AssertEquals('OpenID: token d''identità: il fornitore non ha una chiave «chiave-2»', Rifiuto(Client, TokenChiaveNuova));
  { ha riletto subito, perché le chiavi erano di un momento prima? No: erano appena lette }
  AssertEquals(1, Client.Quante('/chiavi'));
  Client.Adesso := VettoriAdesso + 61;
  AssertEquals('OpenID: token d''identità: il fornitore non ha una chiave «chiave-2»', Rifiuto(Client, TokenChiaveNuova));
  AssertEquals(2, Client.Quante('/chiavi'));
  { ora il fornitore pubblica anche la seconda }
  Client.Chiavi := '{"keys":[' + UnaChiave('chiave-1', ChiaveUnoN) + ',' + UnaChiave('chiave-2', ChiaveDueN) + ']}';
  AssertEquals('OpenID: token d''identità: il fornitore non ha una chiave «chiave-2»', Rifiuto(Client, TokenChiaveNuova));
  AssertEquals(2, Client.Quante('/chiavi'));
  Client.Adesso := VettoriAdesso + 122;
  AssertEquals('accettato', Rifiuto(Client, TokenChiaveNuova));
  AssertEquals(3, Client.Quante('/chiavi'));
  AssertEquals('accettato', Rifiuto(Client, TokenBuono));
  { con due chiavi un token senza nome di chiave non si sa di chi sia }
  AssertEquals('OpenID: token d''identità: il fornitore non ha una chiave «»', Rifiuto(Client, TokenSenzaNomeDiChiave));
  { una chiave con lo stesso nome ma di un altro: la firma non torna }
  AssertEquals('OpenID: token d''identità: la firma non è del fornitore', Rifiuto(Client, TokenFirmaDiUnAltro));
  { chiavi che non sono RSA, o per cifrare, non contano }
  Client := Fornitore();
  Client.Chiavi := '{"keys":[{"kty":"EC","kid":"chiave-1","crv":"P-256","x":"AA","y":"AA"},{"kty":"RSA","use":"enc","kid":"chiave-1","n":"'
    + ChiaveDueN + '","e":"AQAB"},' + UnaChiave('chiave-1', ChiaveUnoN) + ']}';
  AssertEquals('accettato', Rifiuto(Client, TokenBuono));
  Client := Fornitore();
  Client.Chiavi := '{"chiavi":[]}';
  AssertEquals('OpenID: chiavi del fornitore: manca la lista «keys»', Rifiuto(Client, TokenBuono));
  { dopo un'ora il documento si rilegge }
  Client := Fornitore();
  AssertEquals('accettato', Rifiuto(Client, TokenBuono));
  Client.Adesso := VettoriAdesso + 3599;
  Client.Leeway := 100000;
  AssertEquals('accettato', Rifiuto(Client, TokenBuono));
  AssertEquals(1, Client.Quante('/.well-known/openid-configuration'));
  Client.Adesso := VettoriAdesso + 3600;
  AssertEquals('accettato', Rifiuto(Client, TokenBuono));
  AssertEquals(2, Client.Quante('/.well-known/openid-configuration'));
end;

procedure TOidcTests.TheWholeExchange;
var
  Client: TFornitoreDiProva;
  Verifier, Address: string;
  Claims: TPspOidcClaims;
begin
  Client := Fornitore();
  Verifier := 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';
  Address := Client.AuthorizationUrl('stato di prova', 'nonce-di-prova', Verifier);
  AssertEquals('https://fornitore.example/entra?response_type=code&client_id=sito-di-prova'
    + '&redirect_uri=https%3A%2F%2Fsito.example%2Faccesso%2Ftorna&scope=openid%20email%20profile&state=stato%20di%20prova'
    + '&nonce=nonce-di-prova&code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM&code_challenge_method=S256', Address);
  Claims := Client.Redeem('codice/1', Verifier, 'nonce-di-prova');
  AssertEquals('utente-42', Claims.Subject);
  { le richieste: il documento, lo scambio, le chiavi. Nello scambio il segreto va nell'intestazione,
    con nome e segreto scritti per indirizzi; il codice e il Verifier nel corpo }
  AssertEquals(3, Client.Richieste.Count);
  AssertEquals('POST https://fornitore.example/token [grant_type=authorization_code&code=codice%2F1'
    + '&redirect_uri=https%3A%2F%2Fsito.example%2Faccesso%2Ftorna&code_verifier=' + Verifier + '] [Basic '
    + Base64Encode('sito-di-prova:segreto%20del%20sito') + ']', Client.Richieste[1]);
  { un fornitore che vuole il segreto nel corpo }
  Client := Fornitore();
  Client.Documento := Copy(DocumentoBuono, 0, Length(DocumentoBuono) - 1) + ',"token_endpoint_auth_methods_supported":["client_secret_post"]}';
  Client.Redeem('codice', Verifier, 'nonce-di-prova');
  AssertEquals('POST https://fornitore.example/token [grant_type=authorization_code&code=codice'
    + '&redirect_uri=https%3A%2F%2Fsito.example%2Faccesso%2Ftorna&code_verifier=' + Verifier
    + '&client_id=sito-di-prova&client_secret=segreto%20del%20sito] []', Client.Richieste[1]);
  { un indirizzo d'accesso che ha già una domanda }
  Client := Fornitore();
  Client.Documento := ReplaceAll(DocumentoBuono, '/entra"', '/entra?lingua=it"');
  AssertEquals('https://fornitore.example/entra?lingua=it&response_type=code&client_id=', Copy(Client.AuthorizationUrl('s', 'n', Verifier), 0, 71));
  { ciò che chiede si può cambiare }
  Client.Scope := 'openid';
  AssertTrue('scope', Pos('&scope=openid&state=s&', Client.AuthorizationUrl('s', 'n', Verifier)) >= 0);
  try
    Client.AuthorizationUrl('s', 'n', 'corto');
    Fail('un Verifier corto non deve passare');
  except
    on Problem: EPspOidc do
      AssertEquals('OpenID: servono State, Nonce e un Verifier di almeno 43 caratteri', Problem.Message);
  end;
end;

function Guasto(Client: TFornitoreDiProva): string;
begin
  Result := 'accettato';
  try
    Client.Redeem('codice', 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk', 'nonce-di-prova');
  except
    on Problem: EPspOidc do
      Result := Problem.Message;
  end;
end;

procedure TOidcTests.AProviderThatAnswersBadly;
var
  Client: TFornitoreDiProva;
  Creato: string;
begin
  Client := Fornitore();
  Client.StatoToken := 400;
  Client.RispostaToken := '{"error":"invalid_grant","error_description":"codice non valido o già usato"}';
  AssertEquals('OpenID: scambio del codice: il fornitore ha risposto 400 (invalid_grant codice non valido o già usato)', Guasto(Client));
  Client.RispostaToken := '<html>errore</html>';
  AssertEquals('OpenID: scambio del codice: il fornitore ha risposto 400', Guasto(Client));
  Client.StatoToken := 200;
  AssertEquals('OpenID: scambio del codice: la risposta non è un oggetto JSON', Guasto(Client));
  Client.RispostaToken := '{"access_token":"x"}';
  AssertEquals('OpenID: scambio del codice: nella risposta manca «id_token»', Guasto(Client));
  Client.RispostaToken := '{"id_token":"' + TokenAltroNonce + '"}';
  AssertEquals('OpenID: token d''identità con un «nonce» che non è il nostro', Guasto(Client));
  Client.RispostaToken := '{"id_token":"' + DupeString('a', PspOidcMaxAnswer) + '"}';
  AssertEquals('OpenID: scambio del codice: risposta troppo lunga', Guasto(Client));
  try
    Client.Redeem('', 'v', 'n');
    Fail('senza codice');
  except
    on Problem: EPspOidc do
      AssertEquals('OpenID: il fornitore non ha dato un codice', Problem.Message);
  end;
  { nessuna risposta }
  Client := Fornitore();
  Client.Muto := True;
  AssertEquals('OpenID: documento del fornitore: nessuna risposta dal fornitore', Guasto(Client));
  { un documento che parla di un altro, o con indirizzi non cifrati }
  Client := Fornitore();
  Client.Documento := ReplaceAll(DocumentoBuono, '"issuer":"https://fornitore.example"', '"issuer":"https://altro.example"');
  AssertEquals('OpenID: il documento del fornitore dichiara l''emittente «https://altro.example», atteso «https://fornitore.example»', Guasto(Client));
  Client := Fornitore();
  Client.Documento := ReplaceAll(DocumentoBuono, 'https://fornitore.example/token', 'http://fornitore.example/token');
  AssertEquals('OpenID: token_endpoint non è un indirizzo https («http://fornitore.example/token»)', Guasto(Client));
  Client.AllowHttp := True;
  AssertEquals('accettato', Guasto(Client));
  Client := Fornitore();
  Client.Documento := '{"issuer":"https://fornitore.example"}';
  AssertEquals('OpenID: authorization_endpoint non è un indirizzo https («»)', Guasto(Client));
  { un fornitore in chiaro non si ammette, se non per le prove }
  Client := TFornitoreDiProva.Create('http://127.0.0.1:9', 'sito', 'segreto', 'https://sito.example/torna');
  Client.Richieste := TList<String>.Create();
  AssertEquals('OpenID: documento del fornitore non è un indirizzo https («http://127.0.0.1:9/.well-known/openid-configuration»)', Guasto(Client));
  AssertEquals(0, Client.Richieste.Count);
  { l'emittente con la barra in fondo (com'è per alcuni fornitori): il documento sta dove deve }
  Client := TFornitoreDiProva.Create('https://fornitore.example/', 'sito-di-prova', 'segreto', 'https://sito.example/torna');
  Client.Richieste := TList<String>.Create();
  Client.Documento := DocumentoBuono;
  AssertEquals('OpenID: il documento del fornitore dichiara l''emittente «https://fornitore.example», atteso «https://fornitore.example/»', Guasto(Client));
  AssertEquals('GET https://fornitore.example/.well-known/openid-configuration [] []', Client.Richieste[0]);
  Creato := '';
  try
    TPspOidcClient.Create('', 'sito', 'segreto', 'https://sito.example/torna');
  except
    on Problem: EPspOidc do
      Creato := Problem.Message;
  end;
  AssertEquals('OpenID: servono l''indirizzo del fornitore, l''identificativo del sito e l''indirizzo di ritorno', Creato);
end;

function PieceOf(const Address, Name: string): string;
var
  Mark, Finish: Int;
begin
  Result := '';
  Mark := Pos(Name + '=', Address);
  if Mark < 0 then
    Exit;
  Result := Copy(Address, Mark + Length(Name) + 1, Length(Address));
  Finish := Pos('&', Result);
  if Finish >= 0 then
    Result := Copy(Result, 0, Finish);
end;

{ Contro un fornitore in rete, se PSP_TEST_OIDC ne dà l'indirizzo: qui le richieste partono
  davvero (Net.Http.Client), nessun metodo è riscritto.
  - «http://127.0.0.1:PORTA»: tools/fornitore_finto.py su quella porta (identificativo e segreto
    quelli che ha di suo). Il giro intero: l'indirizzo d'accesso, il codice che il fornitore dà
    per «ada@example.com», lo scambio, il token firmato al momento con una chiave nata all'avvio.
  - «https://…»: un fornitore vero (https://accounts.google.com). Senza un utente si prova ciò
    che non lo richiede: il documento e le chiavi letti in HTTPS col certificato controllato. }
procedure TOidcTests.AgainstAProviderOnTheNetwork;
var
  Issuer, State, Nonce, Verifier, Address, Back, Code, Refusal: string;
  Client: TPspOidcClient;
  Browser: THttpClient;
  Response: THttpClientResponse;
  Claims: TPspOidcClaims;
begin
  Issuer := GetEnvironmentVariable('PSP_TEST_OIDC');
  if Issuer = '' then
    Exit;
  State := PspRandomToken();
  Nonce := PspRandomToken();
  Verifier := PspRandomToken();
  if Copy(Issuer, 0, 8) = 'https://' then
  begin
    Client := TPspOidcClient.Create(Issuer, 'sito-di-prova', 'segreto-di-prova', 'https://sito.example/torna');
    Address := Client.AuthorizationUrl(State, Nonce, Verifier);
    AssertEquals('https://', Copy(Address, 0, 8));
    AssertTrue(Address, Pos('response_type=code&client_id=sito-di-prova&', Address) >= 0);
    { un token nostro, firmato da una chiave che il fornitore non ha: per dirlo deve aver letto le sue }
    Refusal := '';
    try
      Client.CheckIdToken(TokenBuono, 'nonce-di-prova');
    except
      on Problem: EPspOidc do
        Refusal := Problem.Message;
    end;
    AssertEquals('OpenID: token d''identità: il fornitore non ha una chiave «chiave-1»', Refusal);
    Exit;
  end;
  Client := TPspOidcClient.Create(Issuer, 'sito-di-prova', 'segreto-di-prova', 'http://127.0.0.1:1/torna');
  { senza AllowHttp un fornitore in chiaro non si interroga nemmeno }
  Refusal := '';
  try
    Client.AuthorizationUrl(State, Nonce, Verifier);
  except
    on Problem: EPspOidc do
      Refusal := Problem.Message;
  end;
  AssertEquals('OpenID: documento del fornitore non è un indirizzo https («' + Issuer + '/.well-known/openid-configuration»)', Refusal);
  Client.AllowHttp := True;
  Address := Client.AuthorizationUrl(State, Nonce, Verifier);
  AssertEquals(Issuer + '/authorize?response_type=code&client_id=sito-di-prova&', Copy(Address, 0, Length(Issuer) + 54));
  { il browser: va dal fornitore, che lo rimanda al sito col codice }
  Browser := THttpClient.Create();
  Browser.MaxRedirects := 0;
  Response := Browser.Get(Address + '&come=ada%40example.com');
  AssertTrue('il fornitore risponde', Response <> nil);
  AssertEquals(302, Response.Status);
  Back := Response.Header('Location');
  AssertEquals('http://127.0.0.1:1/torna?code=', Copy(Back, 0, 30));
  AssertEquals(State, PieceOf(Back, 'state'));
  Code := PieceOf(Back, 'code');
  Claims := Client.Redeem(Code, Verifier, Nonce);
  AssertEquals(Issuer + '|ada@example.com|ada', Claims.Issuer + '|' + Claims.Email + '|' + Claims.Name);
  AssertTrue('verificato', Claims.EmailVerified);
  AssertEquals('finto-', Copy(Claims.Subject, 0, 6));
  { lo stesso codice non vale due volte }
  Refusal := '';
  try
    Client.Redeem(Code, Verifier, Nonce);
  except
    on Problem: EPspOidc do
      Refusal := Problem.Message;
  end;
  AssertEquals('OpenID: scambio del codice: il fornitore ha risposto 400 (invalid_grant codice non valido o già usato)', Refusal);
  { un Verifier che non è quello della partenza: il fornitore non dà il token }
  Response := Browser.Get(Client.AuthorizationUrl(State, Nonce, Verifier) + '&come=ada%40example.com&verificato=no');
  Code := PieceOf(Response.Header('Location'), 'code');
  Refusal := '';
  try
    Client.Redeem(Code, PspRandomToken(), Nonce);
  except
    on Problem: EPspOidc do
      Refusal := Problem.Message;
  end;
  AssertEquals('OpenID: scambio del codice: il fornitore ha risposto 400 (invalid_grant codice non valido o già usato)', Refusal);
  { un nonce che non è il nostro: il token arriva, ma non è per questo giro }
  Response := Browser.Get(Client.AuthorizationUrl(State, Nonce, Verifier) + '&come=ada%40example.com&verificato=no');
  Code := PieceOf(Response.Header('Location'), 'code');
  Refusal := '';
  try
    Client.Redeem(Code, Verifier, PspRandomToken());
  except
    on Problem: EPspOidc do
      Refusal := Problem.Message;
  end;
  AssertEquals('OpenID: token d''identità con un «nonce» che non è il nostro', Refusal);
  { un indirizzo che il fornitore dice di non aver verificato }
  Response := Browser.Get(Client.AuthorizationUrl(State, Nonce, Verifier) + '&come=ada%40example.com&verificato=no');
  Claims := Client.Redeem(PieceOf(Response.Header('Location'), 'code'), Verifier, Nonce);
  AssertTrue('non verificato', (Claims.Email = 'ada@example.com') and not Claims.EmailVerified);
  { il segreto sbagliato }
  Client := TPspOidcClient.Create(Issuer, 'sito-di-prova', 'un altro segreto', 'http://127.0.0.1:1/torna');
  Client.AllowHttp := True;
  Response := Browser.Get(Client.AuthorizationUrl(State, Nonce, Verifier) + '&come=ada%40example.com');
  Refusal := '';
  try
    Client.Redeem(PieceOf(Response.Header('Location'), 'code'), Verifier, Nonce);
  except
    on Problem: EPspOidc do
      Refusal := Problem.Message;
  end;
  AssertEquals('OpenID: scambio del codice: il fornitore ha risposto 401 (invalid_client identificativo o segreto sbagliati)', Refusal);
  { il fornitore cambia chiave: il token dopo è firmato con una che non conosciamo ancora, e si rilegge
    (non prima di un minuto dall'ultima lettura: qui l'orologio è quello vero, quindi un cliente nuovo) }
  Client := TPspOidcClient.Create(Issuer, 'sito-di-prova', 'segreto-di-prova', 'http://127.0.0.1:1/torna');
  Client.AllowHttp := True;
  Response := Browser.Get(Issuer + '/cambia-chiave');
  AssertEquals(200, Response.Status);
  Response := Browser.Get(Client.AuthorizationUrl(State, Nonce, Verifier) + '&come=bea%40example.com');
  Claims := Client.Redeem(PieceOf(Response.Header('Location'), 'code'), Verifier, Nonce);
  AssertEquals('bea@example.com', Claims.Email);
end;

initialization
  RegisterTest(TOidcTests);

end.
