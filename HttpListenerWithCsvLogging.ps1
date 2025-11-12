[CmdletBinding()]
param()

if (-not [System.Net.HttpListener]::IsSupported) {
    throw "System.Net.HttpListener is not supported on this platform."
}

$port = 1000
$prefix = "http://+:$port/"

$scriptDirectory = Split-Path -Path $MyInvocation.MyCommand.Path -Parent
$logFilePath = Join-Path -Path $scriptDirectory -ChildPath "http_requests.csv"

if (-not (Test-Path -LiteralPath $logFilePath)) {
    "Timestamp,ClientIp" | Out-File -FilePath $logFilePath -Encoding utf8
}

$listener = [System.Net.HttpListener]::new()
if (-not $listener.Prefixes.Contains($prefix)) {
    $listener.Prefixes.Add($prefix)
}

$logSemaphore = [System.Threading.SemaphoreSlim]::new(1, 1)

try {
    $listener.Start()
    Write-Host "HTTP listener started on $prefix"
    Write-Host "Logging requests to $logFilePath"

    while ($listener.IsListening) {
        try {
            $context = $listener.GetContext()
        } catch [System.Net.HttpListenerException] {
            break
        } catch {
            throw
        }

        if (-not $context) {
            continue
        }

        $state = [pscustomobject]@{
            Context       = $context
            LogFilePath   = $logFilePath
            LogSemaphore  = $logSemaphore
        }

        [System.Threading.ThreadPool]::QueueUserWorkItem(
            {
                param($s)

                $ctx = $s.Context
                $logPath = $s.LogFilePath
                $semaphore = $s.LogSemaphore

                try {
                    $timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")

                    $remoteEndPoint = $ctx.Request.RemoteEndPoint
                    if ($remoteEndPoint -and $remoteEndPoint.Address) {
                        $clientIp = $remoteEndPoint.Address.ToString()
                    } else {
                        $clientIp = "Unknown"
                    }

                    $line = '{0},{1}' -f $timestamp, $clientIp

                    $acquired = $false
                    try {
                        $acquired = $semaphore.Wait(5000)
                        if ($acquired) {
                            [System.IO.File]::AppendAllText($logPath, $line + [Environment]::NewLine, [System.Text.Encoding]::UTF8)
                        }
                    } finally {
                        if ($acquired) {
                            $null = $semaphore.Release()
                        }
                    }

                    $responseText = "Request received at $timestamp from $clientIp"
                    $buffer = [System.Text.Encoding]::UTF8.GetBytes($responseText)

                    $response = $ctx.Response
                    $response.IgnoreWriteExceptions = $true
                    $response.StatusCode = 200
                    $response.ContentType = "text/plain; charset=utf-8"
                    $response.ContentEncoding = [System.Text.Encoding]::UTF8
                    $response.ContentLength64 = $buffer.Length
                    $response.OutputStream.Write($buffer, 0, $buffer.Length)
                } catch {
                    Write-Warning ("Error handling HTTP request: {0}" -f $_.Exception.Message)
                } finally {
                    try {
                        $ctx.Response.Close()
                    } catch {
                        # Ignore cleanup errors
                    }
                }
            },
            $state
        ) | Out-Null
    }
} finally {
    if ($listener.IsListening) {
        $listener.Stop()
    }
    $listener.Close()
    $logSemaphore.Dispose()
}
