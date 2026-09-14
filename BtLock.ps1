$DeviceName  = "Headset (OnePlus Nord Buds 2r Hands-Free)"
$PollSeconds = 8
$WarnSeconds = 15

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function LogMessage ($message) {
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Write-Host "[$timestamp] $message"
}
function DeviceStatus {
    [array]$devs = @(
        Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object {
            $_.FriendlyName -eq $DeviceName -and
            $_.Class -eq 'AudioEndpoint' -and
            $_.Present -eq $true
        }
    )
    return [bool]($devs.Count -gt 0)
}

function Show-LockWarning {
    LogMessage "Triggering Lock Warning popup..."
    $script:cancelled   = $false
    $script:reconnected = $false

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Bluetooth disconnected"
    $form.Size = New-Object System.Drawing.Size(360, 160)
    $form.StartPosition = "CenterScreen"
    $form.TopMost = $true
    $form.FormBorderStyle = 'FixedDialog'
    $form.ControlBox = $false

    $label = New-Object System.Windows.Forms.Label
    $label.Text = "Bluetooth device disconnected. Locking in $WarnSeconds s..."
    $label.AutoSize = $false
    $label.Size = New-Object System.Drawing.Size(320, 40)
    $label.Location = New-Object System.Drawing.Point(20, 20)
    $form.Controls.Add($label)

    $button = New-Object System.Windows.Forms.Button
    $button.Text = "Cancel"
    $button.Size = New-Object System.Drawing.Size(100, 30)
    $button.Location = New-Object System.Drawing.Point(130, 80)
    $button.Add_Click({
        LogMessage "Lock cancelled by user."
        $script:cancelled = $true
        $form.Close()
    })
    $form.Controls.Add($button)
    $form.AcceptButton = $button

    $remaining = $WarnSeconds
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 1000
    $timer.Add_Tick({
        $remaining--

        if (DeviceStatus) {
            LogMessage "Device reconnected during countdown. Closing popup."
            $script:reconnected = $true
            $timer.Stop()
            $form.Close()
            return
        }
        if ($remaining -le 0) {
            LogMessage "Countdown finished."
            $timer.Stop()
            $form.Close()
            return
        }
        $label.Text = "Bluetooth device disconnected. Locking in $remaining s..."
    })
    $timer.Start()

    $form.Add_Shown({ $form.Activate() })
    [void]$form.ShowDialog()
    $timer.Stop()

    if (-not $script:cancelled -and -not $script:reconnected) {
        LogMessage "Locking workstation now..."
        rundll32.exe user32.dll,LockWorkStation
    } else {
        LogMessage "Lock aborted (Cancelled: $script:cancelled | Reconnected: $script:reconnected)"
    }
}

LogMessage "Starting Bluetooth Monitoring for '$DeviceName'..."
$wasConnected = DeviceStatus
LogMessage "Initial Connection State: $wasConnected"
while ($true) {
    Start-Sleep -Seconds $PollSeconds
    $isConnected = DeviceStatus
    if ($wasConnected -and -not $isConnected) {
        LogMessage "State change detected: Connected -> Disconnected"
        Show-LockWarning
    } elseif (-not $wasConnected -and $isConnected) {
        LogMessage "State change detected: Disconnected -> Connected"
    }
    $wasConnected = $isConnected
}
