# Made-up data for the demo. The same every time (fixed random seed), with
# dates counted back from today so the charts always have a recent year.
random = Random.new(42)

cities = { "Yogyakarta" => [ -7.797, 110.370 ], "Surakarta" => [ -7.575, 110.824 ], "Pekalongan" => [ -6.889, 109.675 ],
           "Cirebon" => [ -6.732, 108.552 ], "Semarang" => [ -6.966, 110.416 ], "Jakarta" => [ -6.208, 106.846 ],
           "Bandung" => [ -6.917, 107.619 ], "Surabaya" => [ -7.257, 112.752 ] }
names = [ "Sari Wulandari", "Budi Santoso", "Dewi Lestari", "Agus Prasetyo", "Rina Kartika", "Joko Susilo",
         "Maya Anggraini", "Hendra Wijaya", "Putri Rahayu", "Bayu Nugroho", "Indah Permata", "Rudi Hartono",
         "Fitri Handayani", "Eko Saputra", "Wulan Sari", "Dimas Pratama", "Ayu Puspita", "Yoga Kurniawan",
         "Nia Ramadhani", "Arif Setiawan", "Lina Marlina", "Fajar Hidayat", "Citra Kirana", "Galih Permana" ]

customers = names.map do |name|
  city, (lat, lng) = cities.to_a.sample(random: random)
  Customer.create!(name: name, email: "#{name.downcase.tr(' ', '.')}@example.com", city: city,
                   latitude: lat + random.rand(-0.05..0.05), longitude: lng + random.rand(-0.05..0.05),
                   created_at: random.rand(200..400).days.ago)
end

batik = [
  [ "Kain Kawung Sogan", 450_000 ], [ "Kain Parang Rusak", 520_000 ], [ "Kain Mega Mendung", 380_000 ],
  [ "Kain Sekar Jagad", 610_000 ], [ "Kain Truntum", 340_000 ], [ "Kain Sido Mukti", 720_000 ],
  [ "Kemeja Batik Lengan Panjang", 285_000 ], [ "Kemeja Batik Lengan Pendek", 235_000 ], [ "Blus Batik Tulis", 395_000 ],
  [ "Selendang Sutra", 175_000 ], [ "Sarung Batik Cap", 145_000 ], [ "Taplak Meja Batik", 120_000 ],
  [ "Tas Batik Kanvas", 95_000 ], [ "Syal Batik", 85_000 ], [ "Dompet Batik", 65_000 ], [ "Masker Batik", 25_000 ]
]
# A swatch per product, drawn rather than photographed: four kawung ovals around a dot, in batik colours.
colours = %w[#6b3e1f #1f3a5f #8a2d2d #3d5a3a #7a5c1e #4a2f5e #2d5a5a #5e3a2a]
swatch = lambda do |index|
  ground, ink = colours[index % colours.size], colours[(index + 3) % colours.size]
  oval = ->(rotation) { %(<ellipse cx="50" cy="26" rx="13" ry="22" fill="#{ink}" transform="rotate(#{rotation} 50 50)"/>) }
  svg = %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><rect width="100" height="100" fill="#{ground}"/>) +
        [ 0, 90, 180, 270 ].map(&oval).join + %(<circle cx="50" cy="50" r="5" fill="#f4e9d8"/></svg>)
  "data:image/svg+xml;utf8,#{ERB::Util.url_encode(svg)}"
end

products = batik.each_with_index.map do |(name, price), index|
  Product.create!(name: name, sku: format("BTK-%03d", index + 1), price: price, stock: random.rand(0..60), active: index != 11,
                  swatch: swatch.(index))
end

statuses = %i[paid paid paid shipped shipped pending pending cancelled]
240.times do |index|
  # More orders in recent months, so the trend rises.
  placed = (random.rand**1.6 * 365).round.days.ago - random.rand(0..86_000).seconds
  status = placed > 6.days.ago ? %i[pending pending paid].sample(random: random) : statuses.sample(random: random)
  order = Order.new(number: format("TK-%05d", 1001 + index), customer: customers.sample(random: random), status: status,
                    notes: (index % 9).zero? ? "Bungkus kado, kirim sebelum akhir pekan." : nil, created_at: placed, updated_at: placed)
  products.sample(random.rand(1..4), random: random).each_with_index do |product, position|
    order.line_items.build(product: product, quantity: random.rand(1..3), unit_price: product.price, position: position + 1)
  end
  order.save!
end

puts "Seeded #{Customer.count} customers, #{Product.count} products and #{Order.count} orders."
