/*
 * App configuration.
 * firebaseUrl: your Firebase Realtime Database URL, for example
 *   https://my-group-default-rtdb.firebaseio.com
 * Leave it empty to start in "local / demo" mode. It can also be entered later
 * inside the app (Admin: More → Settings → Server, User: login screen → ⚙ Server).
 * The build script (build.sh) fills this in from the FIREBASE_URL environment variable.
 */
window.APP_CONFIG = {
  firebaseUrl: 'https://ritikajejene-default-rtdb.asia-southeast1.firebasedatabase.app',
  appName: 'Bhasha Group',
  // Default passwords used until the admin changes them in Settings
  defaultUserPassword: '23476891029127937490018377273999183764683001837466582920288',
  defaultAdminPassword: 'admin@123',
  currency: '₹'
};
