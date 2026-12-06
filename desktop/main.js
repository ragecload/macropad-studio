// Processus principal : fenêtre + autorisations WebHID (aucun module natif nécessaire).
const { app, BrowserWindow, session } = require('electron');
const path = require('path');

const VID = 0x1189, PID = 0x8840;

function createWindow() {
  const win = new BrowserWindow({
    width: 980, height: 700, minWidth: 760, minHeight: 560,
    title: 'MacroPad Studio', backgroundColor: '#1e1f22',
    icon: path.join(__dirname, 'build', 'icon.png'),
    webPreferences: { contextIsolation: true, nodeIntegration: false, sandbox: true },
  });
  win.setMenuBarVisibility(false);

  const ses = win.webContents.session;
  const isPad = (d) => d && d.vendorId === VID && d.productId === PID;

  // Choix automatique du pad : pas de boîte de dialogue à l'utilisateur.
  ses.on('select-hid-device', (event, details, callback) => {
    event.preventDefault();
    const list = details.deviceList.filter(isPad);
    // Préférence pour l'interface propriétaire (usage page 0xFF00) si elle est exposée.
    const best = list.find((d) => d.collections?.some((c) => c.usagePage === 0xff00)) || list[0];
    callback(best ? best.deviceId : '');
  });
  ses.setDevicePermissionHandler((d) => d.deviceType === 'hid' && isPad(d.device));
  ses.setPermissionCheckHandler((_, permission) => permission === 'hid');
  ses.setPermissionRequestHandler((_, permission, cb) => cb(permission === 'hid'));

  win.loadFile(path.join(__dirname, 'src', 'index.html'));
}

app.whenReady().then(() => {
  createWindow();
  app.on('activate', () => { if (BrowserWindow.getAllWindows().length === 0) createWindow(); });
});
app.on('window-all-closed', () => { if (process.platform !== 'darwin') app.quit(); });
