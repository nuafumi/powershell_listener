# PowerShell HTTP Listener with CSV Logging

This repository provides a PowerShell script, `HttpListenerWithCsvLogging.ps1`, that hosts an HTTP listener on port 1000 and records all incoming requests from the local network to a CSV log file. The script supports simultaneous handling of multiple concurrent HTTP connections using asynchronous processing.

## Requirements

- Windows with PowerShell 5.1 or later (or PowerShell 7+)
- Sufficient privileges to register and start an HTTP listener on the chosen port (typically requires running PowerShell as Administrator)

## Usage

1. Open PowerShell with the required privileges (Run as Administrator is recommended).
2. Navigate to the directory containing `HttpListenerWithCsvLogging.ps1`.
3. Execute the script:
   ```powershell
   powershell.exe -ExecutionPolicy Bypass -File .\HttpListenerWithCsvLogging.ps1
   ```
4. From a browser on your local network, navigate to `http://<host-ip>:1000/`.

Each request will receive a plain-text confirmation response and will be appended to `http_requests.csv` located in the same directory as the script. The CSV contains the request timestamp and the client IP address.

## Features

### Concurrent Connection Handling
The script uses asynchronous processing with the ThreadPool to handle multiple simultaneous HTTP connections:
- Each incoming connection is processed independently
- Multiple connections can be handled concurrently without blocking the main listener loop
- Each connection is properly closed after processing (both Response and Context are disposed)
- Failed connections do not affect other active connections

### Logging
- Each request is logged with:
  - Precise timestamp (down to seconds)
  - Client IP address
  - HTTP method and requested path (displayed in console)
- Thread-safe file writing using SemaphoreSlim to prevent concurrent access conflicts

### Testing Multiple Connections
You can test the script with multiple simultaneous connections:
1. Open multiple browser tabs/windows and navigate to `http://localhost:1000/`
2. Open them all at approximately the same time to trigger concurrent connections
3. Check the console output and `http_requests.csv` to verify all requests are logged

To stop the listener, press `Ctrl+C` in the PowerShell window running the script.
