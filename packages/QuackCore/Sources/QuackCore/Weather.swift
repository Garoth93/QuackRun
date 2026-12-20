import Foundation

/// Open-Meteo (free, no key): hourly temperature, precipitation and WMO
/// code for today and tomorrow, enough for the widget timeline.
public enum OpenMeteo {
    public static func forecastURL(lat: Double, lon: Double) -> URL {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.3f", lat)),
            URLQueryItem(name: "longitude", value: String(format: "%.3f", lon)),
            URLQueryItem(name: "hourly", value: "temperature_2m,precipitation,weather_code"),
            URLQueryItem(name: "forecast_days", value: "3"),
            URLQueryItem(name: "timezone", value: "GMT")
        ]
        return c.url!
    }

    struct Response: Decodable {
        struct Hourly: Decodable {
            var time: [String]
            var temperature_2m: [Double?]
            var precipitation: [Double?]
            var weather_code: [Int?]
        }
        var hourly: Hourly
    }

    /// Times are GMT, "yyyy-MM-dd'T'HH:mm".
    public static func decode(_ data: Data, lat: Double, lon: Double, now: Date = Date()) throws -> WeatherSnapshot {
        let r = try JSONDecoder().decode(Response.self, from: data)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "GMT")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        var hours: [WeatherHour] = []
        for (i, t) in r.hourly.time.enumerated() {
            guard let d = f.date(from: t),
                  i < r.hourly.temperature_2m.count, let temp = r.hourly.temperature_2m[i] else { continue }
            let p = i < r.hourly.precipitation.count ? (r.hourly.precipitation[i] ?? 0) : 0
            let code = i < r.hourly.weather_code.count ? (r.hourly.weather_code[i] ?? 0) : 0
            hours.append(WeatherHour(time: d, temperature: temp, precipitation: p, code: code))
        }
        return WeatherSnapshot(fetchedAt: now, lat: lat, lon: lon, hours: hours)
    }
}
