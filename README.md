# ShoEthics

I got tired of having to look up which shoe companies are assholes every time my 
kids grew out of their shoes. So I built this. 
It scrapes live sneaker prices (Amazon, DSW, each brand's own store) with a headless
browser, pairs them with labor-ethics ratings, and spits out `report.html`.


## Requirements

- Ruby (see `.ruby-version`)
- Google Chrome installed at the default macOS path
- The `ferrum` gem: `gem install ferrum` so that the anti-scraper firewalls don't anti-scrape us

## Usage

```sh
ruby shoethics.rb
```

Then open the generated `report.html` in a browser.

## Notes

- Ethics scores/FLA statuses are a snapshot, not live data.
- When a retailer blocks the scrape, hand-checked baseline prices are used and
  the report says so in its "Priced Via" column. 
- This will probably break by the time
  i have to use it again cause the sites will be different, but it'll be easier to fix 
  than it will be to do all the research work again. 
- I need to add more shoebrands. The one here are just cause my kid wanted something akin
  to skate shoes
