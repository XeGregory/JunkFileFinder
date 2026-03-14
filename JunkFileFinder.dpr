program JunkFileFinder;

uses
  Vcl.Forms,
  UJunkFileFinder in 'UJunkFileFinder.pas' {FJunkFileFinder},
  Vcl.Themes,
  Vcl.Styles,
  JunkFileFinder.Core in 'JunkFileFinder.Core.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  TStyleManager.TrySetStyle('Sapphire Kamri');
  Application.CreateForm(TFJunkFileFinder, FJunkFileFinder);
  Application.Run;
end.
