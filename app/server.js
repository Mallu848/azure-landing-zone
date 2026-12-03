const http = require('http');

const port = process.env.PORT || 3000;

// App Service replaces the app setting with the real secret at startup.
// If the Key Vault reference fails, the setting keeps the literal reference text.
function secretStatus() {
  const value = process.env.API_KEY;
  if (!value) {
    return { loaded: false, detail: 'API_KEY is not set' };
  }
  if (value.startsWith('@Microsoft.KeyVault')) {
    return { loaded: false, detail: 'Key Vault reference was not resolved' };
  }
  // Never print the secret itself. Report only that it exists and how long it is.
  return { loaded: true, length: value.length };
}

const server = http.createServer((req, res) => {
  if (req.url === '/health') {
    res.writeHead(200, { 'Content-Type': 'text/plain' });
    return res.end('ok');
  }
  const body = {
    service: 'landing-zone-demo',
    message: 'Secrets come from Key Vault, over a private path.',
    secret: secretStatus(),
    time: new Date().toISOString(),
  };
  res.writeHead(200, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify(body, null, 2));
});

server.listen(port, () => console.log(`Listening on ${port}`));