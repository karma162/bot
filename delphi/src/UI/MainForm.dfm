object frmMain: TfrmMain
  Left = 0
  Top = 0
  Caption = 'L2Bot - Lineage 2 Bot'
  ClientHeight = 700
  ClientWidth = 1024
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poScreenCenter
  OnClose = FormClose
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  PixelsPerInch = 96
  TextHeight = 15
  
  object pnlConnection: TPanel
    Left = 0
    Top = 0
    Width = 220
    Height = 280
    Align = alNone
    Caption = ''
    TabOrder = 0
    
    object lblLoginHost: TLabel
      Left = 8
      Top = 8
      Caption = 'Login Server'
    end
    object edtLoginHost: TEdit
      Left = 8
      Top = 26
      Width = 100
      Height = 23
      Text = '127.0.0.1'
    end
    object lblLoginPort: TLabel
      Left = 114
      Top = 8
      Caption = 'Port'
    end
    object edtLoginPort: TEdit
      Left = 114
      Top = 26
      Width = 50
      Height = 23
      Text = '2106'
    end
    object lblUsername: TLabel
      Left = 8
      Top = 56
      Caption = 'Username'
    end
    object edtUsername: TEdit
      Left = 8
      Top = 74
      Width = 100
      Height = 23
    end
    object lblPassword: TLabel
      Left = 114
      Top = 56
      Caption = 'Password'
    end
    object edtPassword: TEdit
      Left = 114
      Top = 74
      Width = 100
      Height = 23
      PasswordChar = '*'
    end
    object lblServerID: TLabel
      Left = 8
      Top = 104
      Caption = 'Server ID'
    end
    object edtServerID: TEdit
      Left = 8
      Top = 122
      Width = 50
      Height = 23
      Text = '1'
    end
    object lblCharIndex: TLabel
      Left = 70
      Top = 104
      Caption = 'Char Index'
    end
    object edtCharIndex: TEdit
      Left = 70
      Top = 122
      Width = 50
      Height = 23
      Text = '0'
    end
    object btnConnect: TButton
      Left = 8
      Top = 155
      Width = 97
      Height = 30
      Caption = 'Connect'
      TabOrder = 6
      OnClick = btnConnectClick
    end
    object btnDisconnect: TButton
      Left = 111
      Top = 155
      Width = 97
      Height = 30
      Caption = 'Disconnect'
      Enabled = False
      TabOrder = 7
      OnClick = btnDisconnectClick
    end
  end

  object pnlCharacter: TPanel
    Left = 0
    Top = 280
    Width = 220
    Height = 250
    Caption = ''
    TabOrder = 1

    object lblCharName: TLabel
      Left = 8
      Top = 8
      Width = 200
      Height = 20
      Caption = '-'
      Font.Size = 12
      Font.Style = [fsBold]
    end
    object lblLevel: TLabel
      Left = 8
      Top = 32
      Caption = 'Level 0 | Class 0'
    end
    object lblHP: TLabel
      Left = 8
      Top = 55
      Caption = 'HP: 0 / 0'
    end
    object pbHP: TProgressBar
      Left = 8
      Top = 73
      Width = 200
      Height = 16
    end
    object lblMP: TLabel
      Left = 8
      Top = 93
      Caption = 'MP: 0 / 0'
    end
    object pbMP: TProgressBar
      Left = 8
      Top = 111
      Width = 200
      Height = 16
    end
    object lblCP: TLabel
      Left = 8
      Top = 131
      Caption = 'CP: 0 / 0'
    end
    object pbCP: TProgressBar
      Left = 8
      Top = 149
      Width = 200
      Height = 16
    end
    object lblExp: TLabel
      Left = 8
      Top = 175
      Caption = 'EXP: 0'
    end
    object lblSP: TLabel
      Left = 8
      Top = 195
      Caption = 'SP: 0'
    end
    object lblPosition: TLabel
      Left = 8
      Top = 218
      Caption = 'Pos: 0, 0, 0'
    end
  end

  object pcMain: TPageControl
    Left = 224
    Top = 0
    Width = 560
    Height = 700
    ActivePage = tsNearby
    TabOrder = 2
    
    object tsNearby: TTabSheet
      Caption = 'Nearby'
      
      object lblNpcs: TLabel
        Left = 4
        Top = 4
        Caption = 'NPCs'
        Font.Style = [fsBold]
      end
      object sgNpcs: TStringGrid
        Left = 4
        Top = 24
        Width = 540
        Height = 280
        ColCount = 5
        FixedRows = 1
        Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRowSelect]
        TabOrder = 0
      end
      object lblPlayers: TLabel
        Left = 4
        Top = 315
        Caption = 'Players'
        Font.Style = [fsBold]
      end
      object sgPlayers: TStringGrid
        Left = 4
        Top = 335
        Width = 540
        Height = 280
        ColCount = 4
        FixedRows = 1
        Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRowSelect]
        TabOrder = 1
      end
    end
    
    object tsInventory: TTabSheet
      Caption = 'Inventory'
      
      object sgInventory: TStringGrid
        Left = 4
        Top = 4
        Width = 540
        Height = 640
        ColCount = 5
        FixedRows = 1
        Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRowSelect]
        TabOrder = 0
      end
    end
    
    object tsSkills: TTabSheet
      Caption = 'Skills'
      
      object sgSkills: TStringGrid
        Left = 4
        Top = 4
        Width = 540
        Height = 640
        ColCount = 4
        FixedRows = 1
        Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRowSelect]
        TabOrder = 0
      end
    end
    
    object tsScripts: TTabSheet
      Caption = 'Scripts'
      
      object lstScripts: TListBox
        Left = 4
        Top = 4
        Width = 200
        Height = 200
        TabOrder = 0
      end
      object btnLoadScript: TButton
        Left = 210
        Top = 4
        Width = 90
        Height = 28
        Caption = 'Load...'
        OnClick = btnLoadScriptClick
      end
      object btnRunScript: TButton
        Left = 210
        Top = 38
        Width = 90
        Height = 28
        Caption = 'Run'
        OnClick = btnRunScriptClick
      end
      object btnStopScript: TButton
        Left = 210
        Top = 72
        Width = 90
        Height = 28
        Caption = 'Stop'
        OnClick = btnStopScriptClick
      end
      object lblScriptStatus: TLabel
        Left = 210
        Top = 110
        Width = 200
        Caption = 'Idle'
      end
      object memoScriptOutput: TMemo
        Left = 4
        Top = 210
        Width = 540
        Height = 430
        ReadOnly = True
        ScrollBars = ssVertical
        TabOrder = 4
      end
    end
    
    object tsLog: TTabSheet
      Caption = 'Log'
      
      object memoLog: TMemo
        Left = 4
        Top = 4
        Width = 540
        Height = 640
        ReadOnly = True
        ScrollBars = ssVertical
        TabOrder = 0
      end
    end
  end
  
  object pnlBotSettings: TPanel
    Left = 790
    Top = 0
    Width = 234
    Height = 500
    Caption = ''
    TabOrder = 3

    object chkAutoTarget: TCheckBox
      Left = 8
      Top = 30
      Width = 150
      Caption = 'Auto Target'
      Checked = True
      State = cbChecked
    end
    object chkAutoAttack: TCheckBox
      Left = 8
      Top = 52
      Width = 150
      Caption = 'Auto Attack'
      Checked = True
      State = cbChecked
    end
    object chkAutoPickup: TCheckBox
      Left = 8
      Top = 74
      Width = 150
      Caption = 'Auto Pickup'
      Checked = True
      State = cbChecked
    end
    object chkAutoSoulshot: TCheckBox
      Left = 8
      Top = 96
      Width = 150
      Caption = 'Auto Soulshot'
    end
    object chkReturnToSpot: TCheckBox
      Left = 8
      Top = 118
      Width = 150
      Caption = 'Return to Spot'
      Checked = True
      State = cbChecked
    end
    object lblTargetRange: TLabel
      Left = 8
      Top = 150
      Caption = 'Target Range'
    end
    object edtTargetRange: TEdit
      Left = 8
      Top = 168
      Width = 80
      Height = 23
      Text = '2000'
    end
    object lblPickupRange: TLabel
      Left = 8
      Top = 200
      Caption = 'Pickup Range'
    end
    object edtPickupRange: TEdit
      Left = 8
      Top = 218
      Width = 80
      Height = 23
      Text = '250'
    end
    object lblHPPotion: TLabel
      Left = 8
      Top = 250
      Caption = 'HP Potion at %'
    end
    object edtHPPotionPct: TEdit
      Left = 8
      Top = 268
      Width = 80
      Height = 23
      Text = '50'
    end
    object lblMPPotion: TLabel
      Left = 8
      Top = 300
      Caption = 'MP Potion at %'
    end
    object edtMPPotionPct: TEdit
      Left = 8
      Top = 318
      Width = 80
      Height = 23
      Text = '30'
    end
    object btnStartBot: TButton
      Left = 8
      Top = 360
      Width = 100
      Height = 35
      Caption = 'Start Bot'
      OnClick = btnStartBotClick
    end
    object btnStopBot: TButton
      Left = 114
      Top = 360
      Width = 100
      Height = 35
      Caption = 'Stop Bot'
      Enabled = False
      OnClick = btnStopBotClick
    end
  end

  object pnlTarget: TPanel
    Left = 790
    Top = 500
    Width = 234
    Height = 120
    Caption = ''
    TabOrder = 4

    object lblTargetName: TLabel
      Left = 8
      Top = 8
      Width = 210
      Height = 20
      Caption = 'No Target'
      Font.Size = 10
      Font.Style = [fsBold]
    end
    object lblTargetLevel: TLabel
      Left = 8
      Top = 32
      Caption = ''
    end
    object lblTargetHP: TLabel
      Left = 8
      Top = 55
      Caption = 'HP: -'
    end
    object pbTargetHP: TProgressBar
      Left = 8
      Top = 73
      Width = 210
      Height = 16
    end
  end

  object StatusBar: TStatusBar
    Left = 0
    Top = 680
    Width = 1024
    Height = 20
    SimplePanel = True
    SimpleText = 'Disconnected'
  end

  object tmrUpdate: TTimer
    Interval = 500
    OnTimer = tmrUpdateTimer
    Left = 500
    Top = 680
  end
end
