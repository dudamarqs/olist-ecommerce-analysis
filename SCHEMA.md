# Database map

Table and column names are kept exactly as they arrive in the source dataset,
which is Brazilian: table names are Portuguese, column names are English.

## The grain of each table

"Grain" means what a single row represents. Getting the grain wrong is what
produces fan-out and inflated counts.

| Table | One row is... | Rows | Key |
|---|---|---|---|
| `pedidos` (orders) | one order | 99,441 | `order_id` |
| `itens` (items) | **one product within an order** | 112,650 | `order_id` + `order_item_id` |
| `pagamentos` (payments) | **one payment method used on an order** | 103,886 | `order_id` + `payment_sequential` |
| `avaliacoes` (reviews) | one review of an order | 99,224 | `review_id` |
| `clientes` (customers) | **one order, not one person** (see below) | 99,441 | `customer_id` |
| `produtos` (products) | one catalogue product | 32,951 | `product_id` |
| `vendedores` (sellers) | one seller | 3,095 | `seller_id` |
| `categorias` (categories) | one category name translation | 71 | `product_category_name` |
| `geolocalizacao` (geolocation) | one zip-code point | 1,000,163 | `geolocation_zip_code_prefix` |

Note the emphasis: **one order can have several rows in `itens` and several in
`pagamentos`**. Joining both at once and summing a value double-counts. Join
one at a time, aggregating first.

## How the tables connect

```
                          categorias
                              | product_category_name
                          produtos
                              | product_id
   clientes --------- pedidos --------- itens --------- vendedores
   customer_id        order_id          order_id        seller_id
                          |
                          | order_id
                    +-----+-----+
                    |           |
              avaliacoes   pagamentos
```

There are only four join keys in the whole database: `order_id`,
`customer_id`, `product_id`, `seller_id`.

## The columns that matter

**pedidos**
- `order_status` - 'delivered', 'shipped', 'canceled'... (97% is delivered)
- `order_purchase_timestamp` - when the customer ordered. This is the date
  used by every revenue-over-time question.
- `order_delivered_customer_date` - when it reached the customer (NULL if it
  never did)
- `order_estimated_delivery_date` - the date that was promised

  Lateness is `order_delivered_customer_date` minus
  `order_estimated_delivery_date`. Positive means late, negative means it
  arrived early. In DuckDB:
  `date_diff('day', order_estimated_delivery_date, order_delivered_customer_date)`

  Most Olist orders arrive *early*, so lateness bands must cover the negative
  side or the bulk of the base falls into an unnamed bucket.

**itens** - `price` (product value) and `freight_value` (shipping). Revenue for
an order is `SUM(price)` over its rows; add freight only if you say you did.
The analysis in this repository does not.

**pagamentos** - `payment_type` ('credit_card', 'boleto'...),
`payment_installments` (1 means paid in full), `payment_value`.

**avaliacoes** - `review_score`, from 1 to 5. 551 orders carry more than one
review, so this table is not one-to-one with `pedidos`.

**clientes** - `customer_state` (two-letter code: SP, RJ, MG...),
`customer_city`, and the two identity columns explained below.

**produtos** - `product_category_name`, in Portuguese, with underscores.
**categorias** - translates it into `product_category_name_english`.

## The trap in `clientes`

```
99,441 rows
99,441 distinct customer_id
96,096 distinct customer_unique_id   <-- this one is the person
```

`customer_id` is issued **once per order**. Counting repeat purchases by
`customer_id` returns the conclusion that nobody ever ordered twice, and the
number looks entirely plausible. `customer_unique_id` is the person.

## Two things the sanity check reveals

The series is not uniform. **November 2016 has no orders at all**, September
2016 has 4 and December 2016 has 1. At the other end, September 2018 has 16
orders and October 2018 has 4, none of them delivered. `MIN` and `MAX` on the
purchase date hide both facts; only the count per month shows them.
