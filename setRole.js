// setRole.js
const admin = require('firebase-admin');
const fs = require('fs');

// initialize admin sdk with service account
admin.initializeApp({
  credential: admin.credential.cert(require('./serviceAccountKey.json')),
});


async function setUserRole(uid, role) {
  try {
    await admin.auth().setCustomUserClaims(uid, { role });
    console.log(`✅ نقش '${role}' با موفقیت به کاربر ${uid} داده شد.`);
  } catch (error) {
    console.error('❌ خطا در تنظیم نقش:', error);
  }
}
setUserRole('qKI0uqnHp7ajZHMMAI1NU6dQda72', 'admin');
setUserRole('HOHTZm6hIZUzdDS1mi8MJeLYFWx1', 'Fahrgast');
setUserRole('CfUJgsBlLsPOnJw7phbNU0Ajyd73', 'Fahrer');


