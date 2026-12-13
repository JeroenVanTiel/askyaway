package app.askyaway.android

import app.askyaway.core.placefile.HttpClient
import app.askyaway.core.placefile.HttpRequest
import app.askyaway.core.placefile.HttpResponse
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** [HttpClient] on HttpURLConnection: no extra library, no cookies, nothing sent beyond the request. */
class UrlHttpClient(private val timeoutMs: Int = 15_000) : HttpClient {
    override suspend fun send(request: HttpRequest): HttpResponse = withContext(Dispatchers.IO) {
        val connection = URL(request.url).openConnection() as HttpURLConnection
        try {
            connection.requestMethod = request.method
            connection.connectTimeout = timeoutMs
            connection.readTimeout = timeoutMs
            connection.useCaches = false
            request.headers.forEach { (k, v) -> connection.setRequestProperty(k, v) }
            val status = connection.responseCode
            val body = (if (status in 200..299) connection.inputStream else connection.errorStream)?.use { it.readBytes() } ?: ByteArray(0)
            HttpResponse(status, body)
        } finally {
            connection.disconnect()
        }
    }
}
