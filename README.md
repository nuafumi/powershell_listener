# PowerShell HTTP Listener with CSV Logging

This repository provides a PowerShell script, `HttpListenerWithCsvLogging.ps1`, that hosts an HTTP listener on port 1000 and records all incoming requests from the local network to a CSV log file.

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

To stop the listener, press `Ctrl+C` in the PowerShell window running the script.
