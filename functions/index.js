const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");

admin.initializeApp();

/**
 * Cloud Function to send a push notification when a new message is created.
 */
exports.onMessageCreated = onDocumentCreated("chat_rooms/{chatId}/messages/{messageId}", async (event) => {
    const snapshot = event.data;
    if (!snapshot) {
        console.log("No data associated with the event");
        return;
    }

    const messageData = snapshot.data();
    const senderId = messageData.senderId;
    const chatId = event.params.chatId;

    // The chatId is usually "id1_id2". Identify the recipient.
    const userIds = chatId.split("_");
    const receiverId = userIds.find(id => id !== senderId);

    if (!receiverId) {
        console.log("Could not determine receiverId");
        return;
    }

    try {
        // 1. Get the receiver's details (FCM token and Display Name)
        const receiverDoc = await admin.firestore().collection("users").doc(receiverId).get();
        if (!receiverDoc.exists) {
            console.log(`User ${receiverId} not found in Firestore`);
            return;
        }

        const receiverData = receiverDoc.data();
        const fcmToken = receiverData.fcmToken;

        if (!fcmToken) {
            console.log(`User ${receiverId} does not have an fcmToken`);
            return;
        }

        // 2. Get the sender's display name
        const senderDoc = await admin.firestore().collection("users").doc(senderId).get();
        const senderName = senderDoc.exists ? senderDoc.data().displayName : "Someone";

        // 3. Construct the notification message
        // Note: For privacy, we avoid sending the actual message content if it's encrypted.
        // Or we send it and let the app decrypt it if it's a data-only message.
        const message = {
            token: fcmToken,
            notification: {
                title: senderName,
                body: "New message received",
            },
            data: {
                senderId: senderId,
                click_action: "FLUTTER_NOTIFICATION_CLICK"
            },
            android: {
                priority: "high",
                notification: {
                    channelId: "chat_messages",
                    priority: "max",
                    defaultSound: true,
                }
            }
        };

        // 4. Send the message via FCM
        const response = await admin.messaging().send(message);
        console.log(`Successfully sent message to ${receiverId}:`, response);

    } catch (error) {
        console.error("Error sending notification:", error);
    }
});
