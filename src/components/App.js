// Main App component
import { SkyDisplay } from './SkyDisplay.js';
import { PersonCityModel } from '../models/PersonCityModel.js';
import { NotificationSystem } from '../utils/NotificationSystem.js';

export class App {
  constructor() {
    this.skyDisplay = null;
    this.personCityModel = null;
    this.notificationSystem = null;
  }

  init() {
    console.log('A Sky Away app initialized');

    // Initialize our components
    this.personCityModel = new PersonCityModel();
    this.notificationSystem = new NotificationSystem();

    // Create and initialize sky display
    this.skyDisplay = new SkyDisplay('main-container');
    this.skyDisplay.init();

    // Render the main application UI
    this.render();

    // Simulate some initial data
    this.simulateInitialData();
  }

  // Render the main application UI
  render() {
    // Create the main container if it doesn't exist
    let container = document.getElementById('main-container');
    if (!container) {
      container = document.createElement('div');
      container.id = 'main-container';
      document.body.appendChild(container);
    }

    // Add some basic styling
    container.style.cssText = `padding: 20px; font-family: Arial, sans-serif;`;
  }

  // Simulate initial data for demonstration
  simulateInitialData() {
    // Add a sample person
    this.personCityModel.addPerson('Alice', 'New York');
    this.personCityModel.addPerson('Bob', 'London');

    // Send a sample notification
    this.notificationSystem.sendNotification(
      'Welcome to A Sky Away!',
      'Your first person has been added',
      'info'
    );

    // Update sky display with sample data
    if (this.skyDisplay) {
      this.skyDisplay.updateSky({
        cloudCover: 30,
        sunStatus: 'up',
        temperature: 22
      });

      this.skyDisplay.updateWeather({
        temperature: 22,
        conditions: 'Partly Cloudy'
      });
    }
  }
}

export { App };