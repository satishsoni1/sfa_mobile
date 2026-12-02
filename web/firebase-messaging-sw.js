// Firebase Messaging Service Worker
// Project: aurobindo-e72af
// Firebase JS SDK version: 12.18.0
// Aligns with firebase_core_web 3.11.0 (supportedFirebaseJsSdkVersion = 12.18.0).
//
// This file handles BACKGROUND push messages when the Flutter Web app is not
// in the foreground. Flutter's own flutter_service_worker.js handles caching
// and is a separate, independent service worker — they do NOT conflict.
//
// Registration is done in web/index.html via navigator.serviceWorker.register().

importScripts('https://www.gstatic.com/firebasejs/12.18.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/12.18.0/firebase-messaging-compat.js');

// Firebase Web configuration — matches firebase_options.dart
firebase.initializeApp({
  apiKey: 'AIzaSyAp0baOEdMUSX8Rb4vuNofCgNONnkA4jLE',
  authDomain: 'aurobindo-e72af.firebaseapp.com',
  projectId: 'aurobindo-e72af',
  storageBucket: 'aurobindo-e72af.firebasestorage.app',
  messagingSenderId: '773281831134',
  appId: '1:773281831134:web:7b3d6efa5a31c9da7d8a4f',
  measurementId: 'G-5B5BMQ92R7'
});

const messaging = firebase.messaging();

// ─── BACKGROUND MESSAGE HANDLER ─────────────────────────────────────────────
// This fires when the browser tab is in the background, closed, or hidden.
// The Flutter app's onMessage listener handles foreground messages instead.
messaging.onBackgroundMessage((payload) => {
  console.log('[FCM SW] Background message received:', payload);

  const notificationTitle = payload.notification?.title || 'vodo-app Notification';

  const notificationOptions = {
    body: payload.notification?.body || '',
    icon: payload.notification?.image || (payload.data && (payload.data.image || payload.data.image_url)) || '/icons/Icon-192.png',
    image: payload.notification?.image || (payload.data && (payload.data.image || payload.data.image_url)),
    badge: '/icons/favicon-96.png',
    // Preserve custom data payload so it is accessible on notification click.
    data: payload.data || {},
  };

  return self.registration.showNotification(notificationTitle, notificationOptions);
});

// ─── NOTIFICATION CLICK HANDLER ─────────────────────────────────────────────
// Handles clicks on browser-native notifications shown by the service worker.
self.addEventListener('notificationclick', (event) => {
  console.log('[FCM SW] Notification clicked:', event.notification.data);

  event.notification.close();

  // The notification data may contain a route for deep-linking.
  const data = event.notification.data || {};
  let targetUrl = self.location.origin + '/';
  
  if (data.url) {
    targetUrl = data.url;
  } else if (data.link) {
    targetUrl = data.link;
  }

  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clientList) => {
      // If an existing app window is already open, focus it.
      for (const client of clientList) {
        if (client.url.startsWith(self.location.origin) && 'focus' in client) {
          // Pass the notification data to the Flutter app via postMessage
          // so it can navigate to the appropriate screen.
          client.focus();
          client.postMessage({
            type: 'FCM_NOTIFICATION_CLICK',
            data: data,
          });
          return;
        }
      }
      // No existing window — open the app.
      if (clients.openWindow) {
        return clients.openWindow(targetUrl);
      }
    })
  );
});
