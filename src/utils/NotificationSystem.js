// Notification system for the A Sky Away app
export class NotificationSystem {
  constructor() {
    this.notifications = [];
    this.enabled = true;
  }

  // Send a notification
  sendNotification(title, message, type = 'info') {
    if (!this.enabled) return;

    const notification = {
      id: this.generateId(),
      title: title,
      message: message,
      type: type,
      timestamp: new Date().toISOString(),
      read: false
    };

    this.notifications.push(notification);

    // In a real implementation, this would show a browser notification or UI element
    console.log(`Notification: ${title} - ${message}`);

    // Also trigger any event listeners
    this.triggerNotificationEvent(notification);

    return notification;
  }

  // Get unread notifications
  getUnreadNotifications() {
    return this.notifications.filter(notification => !notification.read);
  }

  // Mark notification as read
  markAsRead(notificationId) {
    const notification = this.notifications.find(n => n.id === notificationId);
    if (notification) {
      notification.read = true;
      return notification;
    }
    return null;
  }

  // Get all notifications
  getAllNotifications() {
    return this.notifications;
  }

  // Generate a simple ID
  generateId() {
    return Math.random().toString(36).substr(2, 9);
  }

  // Trigger notification event (placeholder for event system)
  triggerNotificationEvent(notification) {
    // This would typically trigger DOM events or other system hooks
    console.log('Notification event triggered:', notification);
  }
}

export { NotificationSystem };