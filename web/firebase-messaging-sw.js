
importScripts(
  'https://www.gstatic.com/firebasejs/10.7.0/firebase-app-compat.js'
);
importScripts(
  'https://www.gstatic.com/firebasejs/10.7.0/firebase-messaging-compat.js'
);

firebase.initializeApp({
  apiKey: 'AIzaSyBZyLbvakSV111pHGsi_103MSsFchpnopQ',
  authDomain: 'eventnattendancetrackingapp.firebaseapp.com',
  projectId: 'eventnattendancetrackingapp',
  storageBucket: 'eventnattendancetrackingapp.firebasestorage.app',
  messagingSenderId: '223313553443',
  appId: '1:223313553443:web:0466f95815ce4333d32996',
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  console.log('Background message received:', payload);
});
