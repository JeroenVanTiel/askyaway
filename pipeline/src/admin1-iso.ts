// GeoNames admin1 name (as stored in data/city-index.v1.json.gz) to ISO 3166-2 subdivision code.
//
// Nager.Date lists regional holidays as `counties: ["DE-BY", ...]` (ISO 3166-2), while the city
// index only carries the English GeoNames admin1 name. GeoNames admin1 codes are not ISO (DE.02 is
// Bavaria), so the name is the key. A holiday is shown for a city only when its admin1 maps to a
// code listed in `counties`. When no code is known the regional holiday is left out: a missing
// holiday is better than a wrong one (REQ-DAY-004).
//
// Limits:
// - Only countries below are mapped. Nager.Date publishes subdivision data for few countries; for
//   any other country only national holidays are used. Add a country here when Nager data shows
//   `counties` for it; the days test checks every name against the city index.
// - Resolution is admin1 only: municipal holidays (for example Augsburg's peace festival) cannot be
//   told apart from the rest of the state.
// - The city index spells some names differently from ISO (Rheinland-Pfalz, State of Berlin); the
//   test in test/days.test.ts fails if the index changes a name.

const prefix = (cc: string, codes: Record<string, string>): Record<string, string> =>
  Object.fromEntries(Object.entries(codes).map(([name, code]) => [name, `${cc}-${code}`]));

export const ADMIN1_ISO: Record<string, Record<string, string>> = {
  DE: prefix("DE", {
    "Baden-Wurttemberg": "BW", Bavaria: "BY", Brandenburg: "BB", Bremen: "HB", Hamburg: "HH", Hesse: "HE",
    "Lower Saxony": "NI", "Mecklenburg-Vorpommern": "MV", "North Rhine-Westphalia": "NW", "Rheinland-Pfalz": "RP",
    Saarland: "SL", Saxony: "SN", "Saxony-Anhalt": "ST", "Schleswig-Holstein": "SH", "State of Berlin": "BE", Thuringia: "TH",
  }),
  AT: prefix("AT", {
    Burgenland: "1", Carinthia: "2", "Lower Austria": "3", "Upper Austria": "4", Salzburg: "5", Styria: "6",
    Tyrol: "7", Vorarlberg: "8", Vienna: "9",
  }),
  CH: prefix("CH", {
    Aargau: "AG", "Appenzell Ausserrhoden": "AR", "Appenzell Innerrhoden": "AI", "Basel-City": "BS",
    "Basel-Landschaft": "BL", Bern: "BE", Fribourg: "FR", Geneva: "GE", Glarus: "GL", Grisons: "GR", Jura: "JU",
    Lucerne: "LU", "Neuchâtel": "NE", Nidwalden: "NW", Obwalden: "OW", "Saint Gallen": "SG", Schaffhausen: "SH",
    Schwyz: "SZ", Solothurn: "SO", Thurgau: "TG", Ticino: "TI", Uri: "UR", Valais: "VS", Vaud: "VD", Zug: "ZG", Zurich: "ZH",
  }),
  ES: prefix("ES", {
    Andalusia: "AN", Aragon: "AR", Asturias: "AS", "Balearic Islands": "IB", "Basque Country": "PV",
    "Canary Islands": "CN", Cantabria: "CB", "Castille and León": "CL", "Castille-La Mancha": "CM", Catalonia: "CT",
    Ceuta: "CE", Extremadura: "EX", Galicia: "GA", "La Rioja": "RI", Madrid: "MD", Melilla: "ML", Murcia: "MC",
    Navarre: "NC", Valencia: "VC",
  }),
  GB: prefix("GB", { England: "ENG", "Northern Ireland": "NIR", Scotland: "SCT", Wales: "WLS" }),
  CA: prefix("CA", {
    Alberta: "AB", "British Columbia": "BC", Manitoba: "MB", "New Brunswick": "NB", "Newfoundland and Labrador": "NL",
    "Northwest Territories": "NT", "Nova Scotia": "NS", Nunavut: "NU", Ontario: "ON", "Prince Edward Island": "PE",
    Quebec: "QC", Saskatchewan: "SK", Yukon: "YT",
  }),
  AU: prefix("AU", {
    "Australian Capital Territory": "ACT", "New South Wales": "NSW", "Northern Territory": "NT", Queensland: "QLD",
    "South Australia": "SA", Tasmania: "TAS", Victoria: "VIC", "Western Australia": "WA",
  }),
  US: prefix("US", {
    Alabama: "AL", Alaska: "AK", Arizona: "AZ", Arkansas: "AR", California: "CA", Colorado: "CO", Connecticut: "CT",
    Delaware: "DE", "District of Columbia": "DC", Florida: "FL", Georgia: "GA", Hawaii: "HI", Idaho: "ID",
    Illinois: "IL", Indiana: "IN", Iowa: "IA", Kansas: "KS", Kentucky: "KY", Louisiana: "LA", Maine: "ME",
    Maryland: "MD", Massachusetts: "MA", Michigan: "MI", Minnesota: "MN", Mississippi: "MS", Missouri: "MO",
    Montana: "MT", Nebraska: "NE", Nevada: "NV", "New Hampshire": "NH", "New Jersey": "NJ", "New Mexico": "NM",
    "New York": "NY", "North Carolina": "NC", "North Dakota": "ND", Ohio: "OH", Oklahoma: "OK", Oregon: "OR",
    Pennsylvania: "PA", "Rhode Island": "RI", "South Carolina": "SC", "South Dakota": "SD", Tennessee: "TN",
    Texas: "TX", Utah: "UT", Vermont: "VT", Virginia: "VA", Washington: "WA", "West Virginia": "WV",
    Wisconsin: "WI", Wyoming: "WY",
  }),
};

/** ISO 3166-2 code for a city's admin1, or null when the country or name is not mapped. */
export function isoSubdivision(country: string, admin1: string | undefined): string | null {
  if (!admin1) return null;
  return ADMIN1_ISO[country]?.[admin1] ?? null;
}
