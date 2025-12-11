import * as functions from 'firebase-functions';
import * as admin from 'firebase-admin';

admin.initializeApp();

// تابع Cloud Function برای دادن نقش به کاربران
export const setUserRole = functions.https.onCall(async (data, context) => {
  // بررسی اینکه کاربر وارد شده یا نه
  if (!context.auth) {
    throw new functions.https.HttpsError(
      'unauthenticated',
      'برای اختصاص نقش باید وارد حساب کاربری شوید.'
    );
  }

  const requesterUid = context.auth.uid;

  // دریافت اطلاعات کاربری کسی که درخواست داده
  const requesterUser = await admin.auth().getUser(requesterUid);

  // فقط admin اجازه تغییر نقش دارد
  if (requesterUser.customClaims?.role !== 'admin') {
    throw new functions.https.HttpsError(
      'permission-denied',
      'فقط مدیر می‌تواند نقش کاربران را تغییر دهد.'
    );
  }

  const uid: string = data.uid;
  const role: string = data.role;

  // بررسی صحت داده‌های ورودی
  if (!uid || !role) {
    throw new functions.https.HttpsError(
      'invalid-argument',
      'شناسه کاربر و نقش باید مشخص شوند.'
    );
  }

  try {
    await admin.auth().setCustomUserClaims(uid, { role });
    return { message: `نقش '${role}' با موفقیت به کاربر ${uid} داده شد.` };
  } catch (error: any) {
    throw new functions.https.HttpsError('unknown', error.message, error);
  }
});
