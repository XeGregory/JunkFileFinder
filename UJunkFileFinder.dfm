object FJunkFileFinder: TFJunkFileFinder
  Left = 0
  Top = 0
  Caption = 'JunkFileFinder'
  ClientHeight = 444
  ClientWidth = 678
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poDesktopCenter
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  TextHeight = 15
  object ListPaths: TCheckListBox
    AlignWithMargins = True
    Left = 3
    Top = 49
    Width = 200
    Height = 345
    Align = alLeft
    ItemHeight = 20
    TabOrder = 0
    ExplicitTop = 3
    ExplicitHeight = 418
  end
  object ListResults: TListView
    AlignWithMargins = True
    Left = 209
    Top = 49
    Width = 466
    Height = 345
    Align = alClient
    Columns = <>
    GroupView = True
    ReadOnly = True
    RowSelect = True
    ShowColumnHeaders = False
    TabOrder = 1
    ViewStyle = vsReport
    ExplicitWidth = 448
    ExplicitHeight = 297
  end
  object Status: TGroupBox
    AlignWithMargins = True
    Left = 3
    Top = 3
    Width = 672
    Height = 40
    Align = alTop
    Caption = ' ... '
    DoubleBuffered = True
    ParentDoubleBuffered = False
    TabOrder = 2
    object Progress: TProgressBar
      AlignWithMargins = True
      Left = 5
      Top = 20
      Width = 662
      Height = 15
      Align = alClient
      TabOrder = 0
      ExplicitLeft = 88
      ExplicitTop = 32
      ExplicitWidth = 150
      ExplicitHeight = 26
    end
  end
  object PanelBtn: TPanel
    AlignWithMargins = True
    Left = 3
    Top = 400
    Width = 672
    Height = 41
    Align = alBottom
    ShowCaption = False
    TabOrder = 3
    ExplicitLeft = 208
    ExplicitTop = 392
    ExplicitWidth = 185
    object ActStartScan: TButton
      AlignWithMargins = True
      Left = 512
      Top = 4
      Width = 75
      Height = 33
      Align = alRight
      Caption = 'Start Scan'
      TabOrder = 0
      OnClick = ActStartScanClick
      ExplicitLeft = 488
      ExplicitTop = 0
      ExplicitHeight = 25
    end
    object ActClear: TButton
      AlignWithMargins = True
      Left = 593
      Top = 4
      Width = 75
      Height = 33
      Align = alRight
      Caption = 'Clear'
      TabOrder = 1
      OnClick = ActClearClick
      ExplicitTop = 0
    end
  end
end
