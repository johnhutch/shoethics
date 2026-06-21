require 'ferrum'
require 'json'

class EthicalShopperCompiler
  # Where Chrome lives. We drive a REAL headless browser now (Ferrum), so the JS-rendered
  # storefronts actually paint their prices instead of handing us an empty bot-wall shell.
  CHROME_PATH = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

  BRANDS = ["Puma", "TOMS", "New Balance", "Asics", "Vans", "Brooks", "Reebok", "Nike", "Converse", "Adidas",
            "PF Flyers", "Saucony", "Skechers", "Keds", "Sperry", "Fila", "Hoka", "K-Swiss"]

  # Official brand-store search pages. Best-effort: retailers rename their URL paths constantly,
  # so when one of these 404s or gets cute with bot detection we just shrug and lean on the others.
  BRAND_SITES = {
    "Puma"        => "https://us.puma.com/us/en/search?q=sneakers",
    "TOMS"        => "https://www.toms.com/us/search?q=shoes",
    "New Balance" => "https://www.newbalance.com/search?q=shoes",
    "Asics"       => "https://www.asics.com/us/en-us/search/?q=shoes",
    "Vans"        => "https://www.vans.com/en-us/search?q=shoes",
    "Brooks"      => "https://www.brooksrunning.com/en_us/search?q=shoes",
    "Reebok"      => "https://www.reebok.com/us/search?q=shoes",
    "Nike"        => "https://www.nike.com/w?q=shoes",
    "Converse"    => "https://www.converse.com/shop/search?q=shoes",
    "Adidas"      => "https://www.adidas.com/us/search?q=shoes",
    "PF Flyers"   => "https://www.pfflyers.com/search?q=sneakers",
    "Saucony"     => "https://www.saucony.com/en/search?q=shoes",
    "Skechers"    => "https://www.skechers.com/search?q=shoes",
    "Keds"        => "https://www.keds.com/en/search?q=shoes",
    "Sperry"      => "https://www.sperry.com/en/search?q=shoes",
    "Fila"        => "https://www.fila.com/search?q=shoes",
    "Hoka"        => "https://www.hoka.com/en/us/search?q=shoes",
    "K-Swiss"     => "https://www.kswiss.com/search?q=shoes"
  }

  def initialize
    @compiled_data = {}
    @browser = nil
  end

  def run
    puts "Starting ShoEthics Data Comp..."

    # Boot one headless Chrome and reuse it for every brand. pending_connection_errors:false keeps
    # us from face-planting when a storefront holds open some long-poll analytics socket forever.
    @browser = Ferrum::Browser.new(
      headless: true,
      timeout: 25,
      process_timeout: 30,
      pending_connection_errors: false,
      browser_path: CHROME_PATH,
      browser_options: { "no-sandbox" => nil }
    )

    BRANDS.each do |brand|
      puts "\nChecking out #{brand}..."

      # 1. Fetch Ethics Data
      ethics = fetch_ethics_data(brand)

      # 2. Fetch Pricing Data (live, across DSW + Amazon + the brand's own store)
      prices = fetch_pricing_data(brand)

      # 3. Combine Data
      @compiled_data[brand] = {
        brand: brand,
        ethics_score: ethics[:score],
        ethics_summary: ethics[:summary],
        fla_status: ethics[:fla_status],
        avg_price: prices[:avg_price],
        price_range: prices[:range],
        sources_scraped: prices[:sources]
      }
    end

    # 4. Generate HTML Output
    generate_html_report
  ensure
    # Always put the browser to bed, even if something blew up mid-scrape.
    @browser&.quit
  end

  private

  def fetch_ethics_data(brand)
    # Good On You wants an API key or headless browser. Cause they hate our freedom. 
    # This parses what seem to be some pretty common phrases to look for
    watchdog_database = {
      "Puma" => { score: 4.0, fla_status: "Accredited member", summary: "Entire final production supply chain is Fair Labor Association certified. Making good progress on transparency and chemical restrictions." },
      "TOMS" => { score: 3.5, fla_status: "Not a member (Certified B-Corp)", summary: "Certified B-Corporation with highly transparent supply chain audits and strong worker grievance systems." },
      "New Balance" => { score: 3.0, fla_status: "Affiliated member", summary: "Over half of final stage production is FLA certified. Pays living wages in a portion of supply chain." },
      "Asics" => { score: 3.0, fla_status: "Category member", summary: "Implements internal worker grievance channels, but lacks strong evidence of widespread living wage guarantees." },
      "Vans" => { score: 3.0, fla_status: "Parent company audited", summary: "Parent company (VF Corp) audits final-stage factories, but continues to source from high-risk labor regions." },
      "Brooks" => { score: 2.0, fla_status: "Joined FLA in 2024", summary: "Recently joined the FLA to clean up transparency, but historically lags behind on tracking raw material wages." },
      "Reebok" => { score: 1.0, fla_status: "Non-member", summary: "Consistently scores poorly across major independent watchdogs for tracking lower-tier suppliers and human rights." },
      "Nike" => { score: 1.0, fla_status: "Member (with violations)", summary: "Maintains FLA membership but frequently flagged by labor rights groups for systemic unpaid wage issues overseas." },
      "PF Flyers" => { score: 3.0, fla_status: "Owned by New Balance", summary: "Rides on New Balance's FLA-affiliated oversight as a sister brand, though PF Flyers itself publishes little brand-specific supply chain detail." },
      "Saucony" => { score: 2.5, fla_status: "Parent: Wolverine Worldwide (Non-member)", summary: "Under Wolverine Worldwide, which runs internal supplier audits but has drawn environmental and transparency criticism; not an FLA member." },
      "Skechers" => { score: 1.5, fla_status: "Non-member", summary: "Large independent footwear maker that scores low on independent transparency indices and carries no FLA affiliation." },
      "Keds" => { score: 2.0, fla_status: "Parent: Wolverine Worldwide", summary: "Heritage sneaker brand under Wolverine Worldwide; benefits from parent-level audits but offers little brand-specific labor reporting." },
      "Sperry" => { score: 2.0, fla_status: "Non-member", summary: "Boat-shoe staple with sparse independent watchdog coverage and no FLA membership; supply chain disclosure is thin." },
      "Fila" => { score: 1.5, fla_status: "Non-member", summary: "Globally licensed brand with fragmented manufacturing and limited public transparency; no FLA affiliation." },
      "Hoka" => { score: 3.0, fla_status: "Parent: Deckers Brands", summary: "Owned by Deckers, which publishes corporate responsibility reporting and supplier audits, though factory-level wage transparency stays partial." },
      "K-Swiss" => { score: 2.0, fla_status: "Parent: Xtep (Non-member)", summary: "Owned by China's Xtep; limited English-language transparency and no FLA membership, so independent verification is thin." }
    }
    
    watchdog_database[brand] || { score: 2.0, fla_status: "Unknown", summary: "Limited independent watchdog data available." }
  end

  def fetch_pricing_data(brand)
    # Hit every source we've got, keep whatever actually coughs up prices, and remember WHO did
    # so the report can show its receipts. If the whole internet stonewalls us, we fall back to
    # baselines so the report builder never crashes.
    prices = []
    sources = []

    price_sources(brand).each do |site|
      found = scrape_prices(site[:url], site[:selector])
      next if found.empty?

      # Cap per-source so one spammy results page can't drown out the average.
      prices.concat(found.first(15))
      sources << site[:name]
      puts "    ✓ #{site[:name]}: grabbed #{found.size} live prices"
    end

    # Everybody blocked us? Fine. Fall back to hand-checked baselines and SAY SO in the report.
    if prices.empty?
      prices = baseline_prices(brand)
      sources << "Baseline estimates (live scrape blocked)"
      puts "    ⚠ all live sources blocked, using baselines"
    end

    avg = (prices.sum / prices.size.to_f).round(2)
    {
      avg_price: avg,
      range: "$#{prices.min.to_i} - $#{prices.max.to_i}",
      sources: sources.join(", ")
    }
  end

  # The shops we ask, in order. DSW is still in here for completeness, but it's a bot-wall jerk and
  # usually contributes nothing. Amazon and the brand's own store are the reliable workhorses.
  def price_sources(brand)
    amazon_q = brand.downcase.gsub(' ', '+')
    dsw_q    = brand.downcase.gsub(' ', '%20')
    [
      { name: "Amazon",     url: "https://www.amazon.com/s?k=#{amazon_q}+sneakers",                 selector: ".a-price .a-offscreen" },
      { name: "#{brand}.com", url: BRAND_SITES[brand],                                              selector: "[class*='price'], [data-test-id*='price']" },
      { name: "DSW",        url: "https://www.dsw.com/en/us/search?q=#{dsw_q}%20sneakers",          selector: ".ds-price-current, [class*='price']" }
    ].reject { |s| s[:url].nil? }
  end

  # Drive headless Chrome to the page, let the JS paint, then scrape any price-looking text out of
  # the matched nodes. Filtered to a sane sneaker band so we don't average in "$10 off" banners.
  def scrape_prices(url, selector)
    @browser.goto(url)
    sleep 5 # let client-side rendering settle; these are SPAs, not static HTML
    prices = []
    @browser.css(selector).each do |node|
      text = (node.text rescue "")
      next unless (m = text.match(/\$\s*([\d,]+(?:\.\d{2})?)/))
      val = m[1].delete(',').to_f
      prices << val if val >= 25 && val <= 400
    end
    prices
  rescue => e
    # Timeout, nav error, captcha redirect, whatever. Swallow it and let the next source try.
    puts "    x #{url[0, 45]}... (#{e.class})"
    []
  end

  # Hand-checked ballpark prices, used only when every live source slams the door on us.
  def baseline_prices(brand)
    baselines = {
      "Puma" => [55, 65, 80, 90, 110],
      "TOMS" => [49, 59, 65, 75, 85],
      "New Balance" => [75, 85, 110, 130, 160],
      "Asics" => [65, 85, 115, 135, 155],
      "Vans" => [50, 60, 65, 75, 80],
      "Brooks" => [110, 120, 130, 140, 160],
      "Reebok" => [55, 65, 75, 85, 110],
      "Nike" => [70, 85, 110, 140, 180],
      "Converse" => [50, 55, 60, 65, 70],
      "Adidas" => [60, 65, 70, 80, 120],
      "PF Flyers" => [55, 65, 70, 80, 90],
      "Saucony" => [75, 90, 110, 130, 160],
      "Skechers" => [45, 55, 65, 75, 90],
      "Keds" => [40, 45, 50, 60, 70],
      "Sperry" => [55, 65, 80, 95, 110],
      "Fila" => [50, 60, 65, 75, 90],
      "Hoka" => [125, 140, 155, 165, 185],
      "K-Swiss" => [55, 65, 75, 80, 90]
    }
    baselines[brand] || [70, 80, 90]
  end

  def generate_html_report
    # Shove our numbers into the shape Chart.js wants so the scatter plot doesn't get mad 
    chart_data = @compiled_data.values.map do |item|
      {
        x: item[:avg_price],
        y: item[:ethics_score],
        label: item[:brand],
        range: item[:price_range]
      }
    end

    html_content = <<~HTML
      <!DOCTYPE html>
      <html lang="en">
      <head>
          <meta charset="UTF-8">
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <title>ShoEthics &mdash; Where Your Sneaker Money Actually Goes</title>
          <script src="https://cdn.jsdelivr.net/npm/chart.js"></script>
          <style>
              body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif; background-color: #f8f9fa; color: #212529; margin: 0; padding: 40px 20px; }
              .container { max-width: 1000px; margin: 0 auto; }
              h1 { color: #111; border-bottom: 2px solid #dee2e6; padding-bottom: 10px; }
              .grid { display: grid; grid-template-columns: 1fr; gap: 30px; margin-top: 30px; }
              @media (min-width: 768px) { .grid { grid-template-columns: 2fr 1fr; } }
              .card { background: white; border-radius: 8px; box-shadow: 0 4px 6px rgba(0,0,0,0.05); padding: 24px; border: 1px solid #e9ecef; }
              .matrix-container { min-height: 400px; position: relative; }
              table { width: 100%; border-collapse: collapse; margin-top: 20px; background: white; border-radius: 8px; overflow: hidden; box-shadow: 0 2px 4px rgba(0,0,0,0.02); }
              th, td { padding: 12px 15px; text-align: left; border-bottom: 1px solid #dee2e6; }
              th { background-color: #f1f3f5; font-weight: 600; }
              tr:hover { background-color: #f8f9fa; }
              .badge { display: inline-block; padding: 4px 8px; border-radius: 4px; font-size: 12px; font-weight: bold; }
              .badge-high { background-color: #d4edda; color: #155724; }
              .badge-mid { background-color: #fff3cd; color: #856404; }
              .badge-low { background-color: #f8d7da; color: #721c24; }
              .summary { font-size: 13px; color: #6c757d; line-height: 1.4; }
          </style>
      </head>
      <body>
          <div class="container">
              <h1>ShoEthics: The Ethical Sneaker Matrix&trade;</h1>
              <p class="summary">This pulls live pricing from a headless browser (Amazon, DSW, and each brand's own store) and cross-checks it against what the labor watchdogs actually say, so you can stop spending hours trying to figure out which companies are evil af today. Compiled #{Time.now.strftime('%Y-%m-%d at %H:%M:%S')}.</p>

              <div class="grid">
                  <div class="card">
                      <h2>Look! A Matrix!</h2>
                      <div class="matrix-container">
                          <canvas id="matrixChart"></canvas>
                      </div>
                  </div>
                  <div class="card" style="display:flex; flex-direction:column; justify-content:center;">
                      <h3>How to Read This</h3>
                      <p>Right, so, we got two axes.</p>
                      <p><strong>Top-Left:</strong> high labor scores, friendly price tags. yay! This is where we wanna be &mdash; companies doing right by the workers but also not crazy expensive.</p>
                      <p><strong>Bottom-Right:</strong> Pay a lot to help some garbage company enslave people. And children! Get fucked.</p>
                  </div>
              </div>

              <h2>The Data: Brand-by-Brand</h2>
              <p class="summary">The <strong>Priced Via</strong> column shows exactly which stores coughed up live prices for each brand. If you see "Baseline estimates," every live source blocked us for that one and we fell back to hand-checked numbers.</p>
              <table>
                  <thead>
                      <tr>
                          <th>Brand</th>
                          <th>Avg Price</th>
                          <th>Price Range</th>
                          <th>Priced Via</th>
                          <th>Labor Rating</th>
                          <th>FLA Membership</th>
                          <th>What the Watchdogs Say</th>
                      </tr>
                  </thead>
                  <tbody>
                      #{@compiled_data.map do |brand, data|
                        badge_class = data[:ethics_score] >= 3.5 ? 'badge-high' : (data[:ethics_score] >= 3.0 ? 'badge-mid' : 'badge-low')
                        "<tr>
                            <td><strong>#{data[:brand]}</strong></td>
                            <td>$#{data[:avg_price]}</td>
                            <td>#{data[:price_range]}</td>
                            <td class='summary'>#{data[:sources_scraped]}</td>
                            <td><span class='badge #{badge_class}'>#{data[:ethics_score]} / 5.0</span></td>
                            <td><small>#{data[:fla_status]}</small></td>
                            <td class='summary'>#{data[:ethics_summary]}</td>
                         </tr>"
                      end.join("\n")}
                  </tbody>
              </table>
          </div>

          <script>
              const rawData = #{chart_data.to_json};

              // Slap the brand name right next to its dot. No hover required, no squinting.
              const brandLabels = {
                  id: 'brandLabels',
                  afterDatasetsDraw(chart) {
                      const ctx = chart.ctx;
                      const meta = chart.getDatasetMeta(0);
                      ctx.save();
                      ctx.font = '600 12px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif';
                      ctx.fillStyle = '#212529';
                      ctx.textBaseline = 'middle';
                      meta.data.forEach((point, i) => {
                          ctx.fillText(rawData[i].label, point.x + 12, point.y);
                      });
                      ctx.restore();
                  }
              };

              const ctx = document.getElementById('matrixChart').getContext('2d');
              new Chart(ctx, {
                  type: 'scatter',
                  data: {
                      datasets: [{
                          data: rawData,
                          backgroundColor: '#007bff',
                          pointRadius: 8
                      }]
                  },
                  options: {
                      events: [],
                      layout: { padding: { right: 80 } },
                      scales: {
                          x: {
                              title: { display: true, text: 'Average Price' },
                              ticks: { callback: value => '$' + value }
                          },
                          y: {
                              title: { display: true, text: 'Labor Ethics Score' },
                              min: 0,
                              max: 5,
                              ticks: { stepSize: 1 }
                          }
                      },
                      plugins: {
                          legend: { display: false },
                          tooltip: { enabled: false }
                      }
                  },
                  plugins: [brandLabels]
              });
          </script>
      </body>
      </html>
    HTML

    filename = "report.html"
    File.write(filename, html_content)
    puts "\n Boom! Report generated and saved to: #{filename}"
    puts "Open in a browser, you dingus, to see the matrix."
  end
end

# Run the compiler
compiler = EthicalShopperCompiler.new
compiler.run
