# Her see-through window, which picture to show, and the talk menu.

# Fully transparent pixels let clicks through to whatever is behind the cat.
$Win = [Windows.Markup.XamlReader]::Parse(@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Sütlaç ai" WindowStyle="None" AllowsTransparency="True" Background="{x:Null}"
        Topmost="True" ShowInTaskbar="False" ShowActivated="False" ResizeMode="NoResize"
        Width="440" SnapsToDevicePixels="True" UseLayoutRounding="True">
  <Window.Resources>
    <Style x:Key="Bare" TargetType="Button">
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Grid Background="Transparent"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Grid>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <Canvas x:Name="Stage">
    <Image x:Name="Sprite" Stretch="Fill" Cursor="Hand" RenderOptions.BitmapScalingMode="HighQuality">
      <Image.RenderTransform>
        <TransformGroup><ScaleTransform/><RotateTransform/></TransformGroup>
      </Image.RenderTransform>
    </Image>
    <Grid x:Name="Bubble" Width="320" Visibility="Hidden">
      <Grid HorizontalAlignment="Center">
        <StackPanel x:Name="Body" Margin="20,12">
          <Border x:Name="YouTag" HorizontalAlignment="Left" Background="#FFB27A" CornerRadius="9" Padding="9,3,9,4" Margin="0,0,0,5" Visibility="Collapsed">
            <TextBlock x:Name="You" MaxWidth="262" MaxHeight="34" LineHeight="17" TextWrapping="Wrap" TextTrimming="CharacterEllipsis" Foreground="#2A1C12" FontFamily="Segoe UI" FontSize="12.5"/>
          </Border>
          <Grid x:Name="Words" HorizontalAlignment="Left">
            <Canvas><Path x:Name="Paper" Fill="#FFFBF4" Stroke="#26000000" StrokeThickness="1"/></Canvas>
            <TextBlock x:Name="Line" MaxWidth="262" Margin="10,3,10,3" TextWrapping="Wrap" Foreground="#2A2320" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="15" LineHeight="23" LineStackingStrategy="BlockLineHeight"/>
          </Grid>
          <Grid x:Name="Ask" Width="280" Height="52" Margin="0,7,0,0" Visibility="Collapsed">
            <Border x:Name="Slip" HorizontalAlignment="Left" VerticalAlignment="Top" Background="#FFFBF4" BorderBrush="#26000000" BorderThickness="1" CornerRadius="9" Padding="7,2,9,3">
              <Grid>
                <TextBlock x:Name="Hint" Foreground="#8A7F76" FontFamily="Segoe UI" FontSize="13" Margin="3,0,0,0" IsHitTestVisible="False" VerticalAlignment="Center"/>
                <TextBox x:Name="Entry" MaxLength="300" MinWidth="24" MaxWidth="250" Background="Transparent" BorderThickness="0" Foreground="#2A2320" CaretBrush="#E07A35" SelectionBrush="#FFB27A"
                         FontFamily="Segoe UI" FontSize="13" FocusVisualStyle="{x:Null}"/>
              </Grid>
            </Border>
            <Canvas>
              <Polyline x:Name="Thread" Stroke="#F0934F" StrokeThickness="2" StrokeLineJoin="Round" IsHitTestVisible="False"/>
              <Path Data="M8,36 C-5,36 -7,47 1,48 C8,48 7,41 1,42" Stroke="#F0934F" StrokeThickness="2" StrokeEndLineCap="Round" IsHitTestVisible="False"/>
              <Button x:Name="Mic" Canvas.Top="22" Style="{StaticResource Bare}" Width="28" Height="28" ToolTip="Speak to Sütlaç" Cursor="Hand" RenderTransformOrigin="0.5,0.5">
                <Button.RenderTransform><TransformGroup><ScaleTransform/><RotateTransform/></TransformGroup></Button.RenderTransform>
                <Grid>
                  <Ellipse Width="24" Height="24" Fill="#F0934F"/>
                  <TextBlock x:Name="Glyph" Text="&#xE720;" FontFamily="Segoe MDL2 Assets" FontSize="12" Foreground="#16130F" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                  <Path x:Name="Yarn" Data="M3,8 Q12,4 21,8 M1,13 Q12,8 23,13 M3,18 Q11,12 21,18 M8,2 Q15,11 9,22" Width="24" Height="24" Stroke="#8A4A22" StrokeThickness="1.1" Visibility="Collapsed"/>
                </Grid>
              </Button>
            </Canvas>
          </Grid>
        </StackPanel>
      </Grid>
    </Grid>
  </Canvas>
</Window>
'@)
$Ui = @{}
foreach ($n in 'Stage', 'Sprite', 'Bubble', 'YouTag', 'You', 'Words', 'Paper', 'Line', 'Slip', 'Ask', 'Hint', 'Entry', 'Thread', 'Mic', 'Glyph', 'Yarn') { $Ui[$n] = $Win.FindName($n) }

# Two-tone text: what is certain, then the rest in another colour.
function Set-Line([string]$first, [string]$rest, $brush) {
  if ($S.shown -ceq "$first|$rest") { return }
  $S.shown = "$first|$rest"
  $Ui.Line.Inlines.Clear()
  $Ui.Line.Inlines.Add((New-Object Windows.Documents.Run $first))
  $Ui.Line.Inlines.Add((New-Object Windows.Documents.Run $rest -Property @{ Foreground = $brush }))
  Set-Paper $(if ($brush -eq 'Transparent') { $first.Length } else { $first.Length + $rest.Length })
}

# A slip of paper behind each line of words, only as wide as what has been written so far.
function Set-Paper([int]$count) {
  $Ui.Words.Visibility = 'Visible'; $Ui.Line.UpdateLayout()
  $all = $Ui.Line.ContentStart.GetInsertionPosition('Forward'); $slips = @()
  $end = if ($count) { $all } else { $null }
  if ($end) {
    $run = $Ui.Line.Inlines.FirstInline
    $end = if ($count -le $run.Text.Length) { $run.ContentStart.GetPositionAtOffset($count) } else { $Ui.Line.ContentEnd }
  }
  $from = $all
  while ($end -and $from) {
    $next = $from.GetLineStartPosition(1)
    $last = -not $next -or $next.CompareTo($end) -ge 0
    $stop = if ($last) { $end } else { $next.GetNextInsertionPosition('Backward') }
    $a = $from.GetCharacterRect('Forward'); $b = $stop.GetCharacterRect('Backward')
    if ($a.IsEmpty -or $b.IsEmpty) { break }
    $slips += @{ top = [Math]::Floor($a.Top / 23) * 23; lines = 1; wide = [Math]::Max(24, $b.Right + 20) }
    $from = if ($last) { $null } else { $next }
  }
  # Lines of nearly the same length share one edge, so the outline steps instead of wobbling.
  $steps = @()
  foreach ($k in $slips) {
    if ($steps.Count -and [Math]::Abs($steps[-1].wide - $k.wide) -lt 22) { $steps[-1].lines++; $steps[-1].wide = [Math]::Max($steps[-1].wide, $k.wide) } else { $steps += $k }
  }
  $paper = $null
  foreach ($k in $steps) {
    $piece = New-Object Windows.Media.RectangleGeometry (New-Object Windows.Rect 0, $k.top, $k.wide, (23 * $k.lines + 6)), 9, 9
    $paper = if ($paper) { [Windows.Media.Geometry]::Combine($paper, $piece, 'Union', $null) } else { $piece }
  }
  if ($steps.Count -gt 1) {  # one straight left edge
    $side = New-Object Windows.Media.RectangleGeometry (New-Object Windows.Rect 0, 12, 12, $steps[-1].top)
    $paper = [Windows.Media.Geometry]::Combine($paper, $side, 'Union', $null)
  }
  $Ui.Paper.Data = $paper
}

function Move-Window {
  $Win.Left = [Math]::Round($S.x - $Stage / 2 * $S.dpi) / $S.dpi
  $Win.Top = [Math]::Round($S.y) / $S.dpi - $Win.Height
}

function Set-Layout {
  $Win.Height = $Feet * $S.scale + $Headroom
  $Ui.Sprite.Width = $Wide * $S.scale; $Ui.Sprite.Height = $Tall * $S.scale
  [Windows.Controls.Canvas]::SetLeft($Ui.Sprite, ($Stage - $Ui.Sprite.Width) / 2)
  [Windows.Controls.Canvas]::SetLeft($Ui.Bubble, ($Stage - $Panel) / 2)
  [Windows.Controls.Canvas]::SetBottom($Ui.Sprite, - ($Tall - $Feet) * $S.scale)
  $S.panelAt = $Feet * $S.scale + 6; [Windows.Controls.Canvas]::SetBottom($Ui.Bubble, $S.panelAt)
  Move-Window
}

# Choose the picture for this moment. $S.lift raises her off the ground while bounding.
function Get-Picture([double]$now) {
  $m = $S.move; $S.lift = 0
  if ($Cat.held) { return Get-Seated front ((Test-EyesClosed $Cat $now) -or $now -lt $S.blinkUntil) $false }
  if ($S.fall) { return Get-Art leap 0 $S.left }
  if ($now -lt $S.landUntil) { return Get-Art crouch 0 $S.left }
  if ($m) {
    if ($m.hop) { return Get-Art leap 0 $S.left }
    if ($m.leapt) { return Get-Art crouch ([int][Math]::Floor($now / 90) % 4) $S.left }  # about to leap
    if ($now -lt $m.readyAt) { return Get-Art stand 0 $S.left }
    if (-not $m.fast) { return Get-Art walk (Get-Stride $m.walked) $S.left }
    $b = Get-Bound $m.walked; $S.lift = $b.up
    return Get-Art $b.name 0 $S.left
  }
  if ($Cat.asleep) { return Get-Art sleep ([int][Math]::Floor($now / 600) % 6) $S.left }
  if ($S.act) {
    $i = Get-ActFrame $S.act.name ($now - $S.act.at)
    if ($null -ne $i) { return Get-Art $S.act.name $i ($S.left -and -not $Acts[$S.act.name].front) }
    $S.act = $null
  }
  $closed = (Test-EyesClosed $Cat $now) -or $now -lt $S.blinkUntil
  Get-Seated $Cat.face $closed ([Math]::Floor($now / 1300) % 2 -eq 1)
}

function Show-Frame([double]$now) {
  $p = Get-Picture $now
  if ($S.lift -ne $S.lifted) { $S.lifted = $S.lift; [Windows.Controls.Canvas]::SetBottom($Ui.Sprite, ($S.lift - $Tall + $Feet) * $S.scale) }
  if ($S.bitmap -eq $p.bitmap) { return }
  $S.bitmap = $p.bitmap
  $Ui.Sprite.Source = $p.image
}

function Start-Act([string]$name, [double]$now) {
  $S.act = @{ name = $name; at = $now }
  if ($Acts[$name].front) { $Cat.face = 'front' } else { $Cat.face = if ($S.left) { 'left' } else { 'right' } }
}

function Start-Animation($target, $property, $from, $to, $ms, [switch]$loop, [switch]$back) {
  $a = New-Object Windows.Media.Animation.DoubleAnimation $from, $to, ([TimeSpan]::FromMilliseconds($ms))
  $a.AutoReverse = [bool]($loop -or $back)
  if ($loop) { $a.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever }
  $a.FillBehavior = 'Stop'
  $target.BeginAnimation($property, $a)
}

function Set-Dangle([bool]$on) {
  $turn = $Ui.Sprite.RenderTransform.Children[1]
  $p = [Windows.Media.RotateTransform]::AngleProperty
  $Ui.Sprite.RenderTransformOrigin = if ($on) { '0.5,0.1' } else { '0.5,0.95' }
  if ($on) { Start-Animation $turn $p -4 4 700 -loop } else { $turn.BeginAnimation($p, $null) }
}

# A heart or a "z" drifting up from the cat.
function Show-Float([string]$text, [string]$color, [double]$offset) {
  # Drop the ones that have finished.
  foreach ($old in @($Ui.Stage.Children | Where-Object { $_.Tag -is [double] -and $_.Tag -lt (Get-Now) })) { $Ui.Stage.Children.Remove($old) }
  $t = New-Object Windows.Controls.TextBlock
  $t.Text = $text; $t.FontSize = 20; $t.FontWeight = 'Bold'; $t.Foreground = $color; $t.IsHitTestVisible = $false
  $t.Tag = [double](Get-Now) + 1500; $t.Opacity = 0
  [Windows.Controls.Canvas]::SetLeft($t, $Stage / 2 + $offset * $S.scale)
  [void]$Ui.Stage.Children.Add($t)
  $from = $Win.Height - 105 * $S.scale
  Start-Animation $t ([Windows.Controls.Canvas]::TopProperty) $from ($from - 44) 1500
  Start-Animation $t ([Windows.UIElement]::OpacityProperty) 1 0 1500
}

# Say something. Answers to you are typed out, then finished with one meow.
function Show-Reaction($r, [bool]$answer = $false) {
  if (-not $r) { return }
  if ($r.kind -eq 'purr') { foreach ($o in -34, 4, 30) { Show-Float ([string][char]0x2665) '#FF8FA3' $o } }
  if (-not $r.text) { return }
  if (-not $answer -and (Get-Random -Maximum 5) -lt 2) { $r.text = Add-Name $r.text (Get-HumanName $Mind.facts) }
  $S.said = $r.text
  $S.saidAt = Get-Now
  if ($answer) { $S.typing = @{ text = $r.text; at = $S.saidAt; meow = -not $r.serious }; Set-Line '' $r.text 'Transparent' }
  else { $S.typing = $null; Set-Line $r.text '' 'Transparent' }
  Show-Panel
  $S.hushAt = $S.saidAt + 2600 + 70 * [Math]::Max(9, $r.text.Length)
}

function Show-Panel {
  if ($Ui.Bubble.Visibility -eq 'Visible') { return }
  $Ui.Bubble.Visibility = 'Visible'
  Start-Animation $Ui.Bubble ([Windows.UIElement]::OpacityProperty) 0 1 180
}

function Update-Typing([double]$now) {
  $t = $S.typing
  if (-not $t) { return }
  $n = [Math]::Max(0, [int](($now - $t.at) / 24))
  if ($n -lt $t.text.Length) { Set-Line $t.text.Substring(0, $n) $t.text.Substring($n) 'Transparent'; return }  # laid out in full, so nothing jumps
  Set-Line $t.text '' 'Transparent'
  $S.typing = $null
  if ($t.meow) { Invoke-Meow }
}

# The menu is one thread of yarn. You write on it; it ripples with your voice, and your words
# appear above it as she makes them out; while she thinks, the ball rolls along it.
function Update-Panel([double]$now) {
  if ($Ui.Bubble.Visibility -ne 'Visible') { return }
  Update-Typing $now
  # High up on a window a tall panel would leave the screen, so let it slide down over her instead.
  $room = ($S.y - (Get-AreaAt (Get-Areas) $S.x ($S.y - 40)).Y) / $S.dpi - $Ui.Bubble.ActualHeight - 4
  $at = [Math]::Min($Feet * $S.scale + 6, [Math]::Max(0, $room))
  if ($at -ne $S.panelAt) { $S.panelAt = $at; [Windows.Controls.Canvas]::SetBottom($Ui.Bubble, $at) }
  $state = if ($Ears.state -eq 'listening') { 'listening' } elseif ($Ears.state -or $Mind.ask) { 'thinking' } else { '' }
  if ($S.state -ne $state) {
    $S.state = $state; $S.stateAt = $now
    $Ui.Glyph.Visibility = if ($state -eq 'thinking') { 'Collapsed' } else { 'Visible' }
    $Ui.Yarn.Visibility = if ($state -eq 'thinking') { 'Visible' } else { 'Collapsed' }
  }
  if ($state -eq 'listening') {
    $sure = $Ears.words.sure; $guess = $Ears.words.guess
    if (-not ($sure + $guess)) { $guess = [string][char]0x2026 }
    if ($sure.Length -gt 170) { $sure = [string][char]0x2026 + $sure.Substring($sure.Length - 170) }  # a long speech: follow the end
    Set-Line $(if ($sure) { "$sure " }) $guess '#D9772F'
  }
  $you = if ($state -ne 'listening' -and $S.chatting) { $S.you }
  if ($S.youShown -cne $you) { $S.youShown = $you; $Ui.You.Text = $you; $Ui.YouTag.Visibility = if ($you) { 'Visible' } else { 'Collapsed' } }
  $hide = $state -eq 'thinking' -and -not $S.typing -and $you
  $Ui.Words.Visibility = if ($hide) { 'Collapsed' } else { 'Visible' }
  $hint = if ($Ui.Entry.Text -or $state) { '' } else { 'ask me something' }
  if ($Ui.Hint.Text -ne $hint) { $Ui.Hint.Text = $hint }
  $Ui.Slip.Opacity = if ($state -and -not $Ui.Entry.Text) { 0 } else { 1 }
  if (-not $S.chatting) { return }

  $level = if ($state -eq 'listening') { [Math]::Min(1, $Ears.engine.AudioLevel / 45) } else { 0 }
  $S.level += ($level - $S.level) * 0.35
  $to = if ($state -eq 'thinking') { 126 + 126 * [Math]::Cos(($now - $S.stateAt) / 650) } else { 252 }
  $S.ball += ($to - $S.ball) * 0.3
  $still = -not $state -and $S.level -lt 0.01 -and $S.ball -gt 251.5
  if ($still -and $S.threaded -eq 'still') { return }  # nothing to redraw
  $S.threaded = if ($still) { 'still' } else { '' }
  if ($still) { $S.ball = 252; $S.level = 0 }
  [Windows.Controls.Canvas]::SetLeft($Ui.Mic, $S.ball)
  $Ui.Mic.RenderTransform.Children[0].ScaleX = $Ui.Mic.RenderTransform.Children[0].ScaleY = 1 + 0.22 * $S.level
  $Ui.Mic.RenderTransform.Children[1].Angle = if ($state -eq 'thinking') { ($S.ball - 252) * 4.8 } else { 0 }  # rolls without slipping
  $points = New-Object Windows.Media.PointCollection 55
  foreach ($i in 0..54) {
    $t = $i / 54
    $up = if ($S.level) { 15 * $S.level * [Math]::Sin([Math]::PI * $t) * (0.65 * [Math]::Sin($now / 90 - $i * 0.42) + 0.35 * [Math]::Sin($now / 57 + $i * 0.71)) } else { 0 }
    $points.Add((New-Object Windows.Point (8 + 258 * $t), (36 + $up)))
  }
  $Ui.Thread.Points = $points
}
