// Data model for person and city information
export class PersonCityModel {
  constructor() {
    this.persons = [];
    this.cities = [];
  }

  // Add a person with associated city
  addPerson(personName, cityName) {
    const person = {
      id: this.generateId(),
      name: personName,
      city: cityName,
      addedAt: new Date().toISOString()
    };

    this.persons.push(person);

    // Also track the city
    if (!this.cities.includes(cityName)) {
      this.cities.push(cityName);
    }

    return person;
  }

  // Get all persons
  getPersons() {
    return this.persons;
  }

  // Get all cities
  getCities() {
    return this.cities;
  }

  // Find person by name
  findPersonByName(name) {
    return this.persons.find(person => person.name === name);
  }

  // Generate a simple ID
  generateId() {
    return Math.random().toString(36).substr(2, 9);
  }
}

export { PersonCityModel };