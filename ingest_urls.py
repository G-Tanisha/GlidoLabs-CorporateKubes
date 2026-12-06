import sys
import requests
from bs4 import BeautifulSoup

# The active n8n webhook URL we created for ingestion
WEBHOOK_URL = "https://n8n2.glidolabs.com/webhook/ingest-data"

def scrape_and_ingest(url):
    print(f"Scraping content from: {url}")
    try:
        # Fetch page content
        response = requests.get(url, headers={"User-Agent": "Mozilla/5.0"}, timeout=10)
        response.raise_for_status()
        
        # Parse HTML
        soup = BeautifulSoup(response.text, 'html.parser')
        
        # Extract title
        title = soup.title.string.strip() if soup.title else url
        
        # Remove script and style elements to clean the text
        for script in soup(["script", "style", "nav", "footer"]):
            script.decompose()
            
        # Get text content
        text = soup.get_text(separator=' ')
        
        # Clean up whitespace
        lines = (line.strip() for line in text.splitlines())
        chunks = (phrase.strip() for line in lines for phrase in line.split("  "))
        clean_text = "\n".join(chunk for chunk in chunks if chunk)
        
        # Payload for n8n ingestion webhook
        payload = {
            "url": url,
            "title": title,
            "text": clean_text
        }
        
        # Send data to n8n
        print(f"Sending data to n8n webhook: {title} ({len(clean_text)} chars)")
        post_response = requests.post(WEBHOOK_URL, json=payload, timeout=15)
        post_response.raise_for_status()
        print(f"Successfully ingested: {url}\n")
        
    except Exception as e:
        print(f"Error processing {url}: {e}\n")

if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: python ingest_urls.py <url1> <url2> ...")
        # Default list of URLs to ingest for demonstration
        default_urls = [
            "https://glidolabs.com",
            "https://corporatekubes.com"
        ]
        print(f"No URLs specified. Running with defaults: {default_urls}")
        for url in default_urls:
            scrape_and_ingest(url)
    else:
        urls = sys.argv[1:]
        for url in urls:
            scrape_and_ingest(url)
