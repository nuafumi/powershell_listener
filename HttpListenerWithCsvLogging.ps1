[CmdletBinding()]
param()

if (-not [System.Net.HttpListener]::IsSupported) {
    throw "System.Net.HttpListener is not supported on this platform."
}

$port = 1000
$prefix = "http://+:$port/"

$scriptDirectory = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Path $MyInvocation.MyCommand.Path -Parent }
$logFilePath = Join-Path -Path $scriptDirectory -ChildPath "http_requests.csv"

try {
    if (-not (Test-Path -LiteralPath $logFilePath)) {
        $header = "Timestamp,ClientIp"
        [System.IO.File]::WriteAllText($logFilePath, $header + [Environment]::NewLine, [System.Text.Encoding]::UTF8)
    }
} catch {
    throw "Failed to initialize log file '$logFilePath': $($_.Exception.Message)"
}

function Get-ClientIp {
    param(
        [Parameter(Mandatory = $true)]
        [System.Net.HttpListenerContext]
        $Context
    )

    $clientIp = "Unknown"

    try {
        $remoteEndPoint = $Context.Request.RemoteEndPoint
        if ($remoteEndPoint -and $remoteEndPoint.Address) {
            $clientIp = $remoteEndPoint.Address.ToString()
        } elseif (-not [string]::IsNullOrWhiteSpace($Context.Request.UserHostAddress)) {
            $clientIp = $Context.Request.UserHostAddress
        }
    } catch {
        Write-Warning ("Failed to determine client IP: {0}" -f $_.Exception.Message)
    }

    return $clientIp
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
        $context = $null

        try {
            $context = $listener.GetContext()
        } catch [System.Net.HttpListenerException] {
            if (-not $listener.IsListening) {
                break
            }

            Write-Warning ("HttpListener error while waiting for a request: {0}" -f $_.Exception.Message)
            Start-Sleep -Milliseconds 200
            continue
        } catch [System.ObjectDisposedException] {
            break
        } catch {
            Write-Warning ("Unexpected error while waiting for an HTTP request: {0}" -f $_.Exception.Message)
            Start-Sleep -Milliseconds 200
            continue
        }

        if ($null -eq $context) {
            continue
        }

        try {
            $timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
            $clientIp = Get-ClientIp -Context $context
            $logLine = '{0},{1}' -f $timestamp, $clientIp

            $acquired = $false
            try {
                $acquired = $logSemaphore.Wait(5000)
                if ($acquired) {
                    [System.IO.File]::AppendAllText($logFilePath, $logLine + [Environment]::NewLine, [System.Text.Encoding]::UTF8)
                } else {
                    Write-Warning "Timed out waiting to write to the log file."
                }
            } catch {
                Write-Warning ("Failed to append to log file '{0}': {1}" -f $logFilePath, $_.Exception.Message)
            } finally {
                if ($acquired) {
                    $null = $logSemaphore.Release()
                }
            }

            $responseText = "Request received at $timestamp from $clientIp"
            $buffer = [System.Text.Encoding]::UTF8.GetBytes($responseText)

            $response = $context.Response
            $response.IgnoreWriteExceptions = $true
            $response.StatusCode = 200
            $response.ContentType = "text/plain; charset=utf-8"
            $response.ContentEncoding = [System.Text.Encoding]::UTF8
            $response.ContentLength64 = $buffer.Length

            try {
                $response.OutputStream.Write($buffer, 0, $buffer.Length)
            } catch {
                Write-Warning ("Failed to send HTTP response: {0}" -f $_.Exception.Message)
            }
        } catch {
            Write-Warning ("Error handling HTTP request: {0}" -f $_.Exception.Message)

            try {
                $errorResponse = $context.Response
                $errorResponse.StatusCode = 500
                $errorResponse.ContentType = "text/plain; charset=utf-8"

                $errorText = "Internal Server Error"
                $errorBuffer = [System.Text.Encoding]::UTF8.GetBytes($errorText)
                $errorResponse.ContentLength64 = $errorBuffer.Length

                try {
                    $errorResponse.OutputStream.Write($errorBuffer, 0, $errorBuffer.Length)
                } catch {
                    Write-Warning ("Failed to send HTTP error response: {0}" -f $_.Exception.Message)
                }
            } catch {
                Write-Warning ("Failed to prepare HTTP error response: {0}" -f $_.Exception.Message)
            }
        } finally {
            try {
                $context.Response.Close()
            } catch {
                # Ignore cleanup errors
            }
        }
    }
} finally {
    if ($listener.IsListening) {
        $listener.Stop()
    }

    $listener.Close()
    $logSemaphore.Dispose()
}
