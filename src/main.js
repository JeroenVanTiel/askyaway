// Main application entry point for A Sky Away app
import { App } from './components/App.js';

// Initialize the application
document.addEventListener('DOMContentLoaded', () => {
  const app = new App();
  app.init();
});

export { App };