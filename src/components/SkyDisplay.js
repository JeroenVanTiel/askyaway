// Sky display component for showing the live sky
export class SkyDisplay {
  constructor(containerId) {
    this.containerId = containerId;
    this.element = null;
  }

  init() {
    // Initialize the sky display
    this.createElement();
  }

  createElement() {
    const container = document.getElementById(this.containerId);
    if (container) {
      this.element = document.createElement('div');
      this.element.id = 'sky-display';
      this.element.className = 'sky-display';
      this.element.innerHTML = `
        <div class="sky-header">
          <h2>Sky Status</h2>
        </div>
        <div class="sky-content">
          <div class="current-sky" id="current-sky">
            <p>Loading sky data...</p>
          </div>
          <div class="weather-info">
            <p>Temperature: --°C</p>
            <p>Conditions: --</p>
          </div>
        </div>
      `;
      container.appendChild(this.element);
    }
  }

  updateSky(data) {
    if (this.element) {
      // Update the sky display with new data
      const currentSky = document.getElementById('current-sky');
      if (currentSky) {
        currentSky.innerHTML = `
          <div class="sky-visualization">
            <div class="sun-position"></div>
            <div class="cloud-cover">Cloud Cover: ${data.cloudCover || 0}%</div>
            <div class="sun-status">Sun: ${data.sunStatus || 'Unknown'}</div>
          </div>
        `;
      }
    }
  }

  updateWeather(weatherData) {
    if (this.element) {
      const tempElement = this.element.querySelector('.weather-info p:nth-child(1)');
      const conditionsElement = this.element.querySelector('.weather-info p:nth-child(2)');

      if (tempElement) {
        tempElement.textContent = `Temperature: ${weatherData.temperature || '--'}°C`;
      }

      if (conditionsElement) {
        conditionsElement.textContent = `Conditions: ${weatherData.conditions || '--'}`;
      }
    }
  }
}

export { SkyDisplay };