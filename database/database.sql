begin;
create schema if not exists private;
create table public.category(id integer primary key, name text unique not null);
create table public.product(id integer primary key,category_id integer not null references public.category,name text not null unique, description text not null,price numeric(10,2) not null check(price>0),stock integer not null check(stock>=0),image text not null);
create table public.customers(id uuid primary key references auth.users on delete cascade,display_name text not null check(length(trim(display_name)) between 1 and 100));
create table public.orders(id uuid primary key default gen_random_uuid(),customer_id uuid not null references public.customers,request_id uuid not null, created_at timestamptz not null default now(),status text not null default 'Confirmed' check(status in ('Confirmed','Dispatched','Delivered')),shipping text not null, total numeric(12,2) not null check(total>=0),unique(customer_id,request_id));
create table public.order_items(order_id uuid references public.orders,product_id integer references public.product,quantity integer not null check(quantity between 1 and 99),unit_price numeric(10,2) not null check(unit_price>0),primary key(order_id,product_id));
create table public.favourites(customer_id uuid references auth.users on delete cascade,product_id integer references public.product,primary key(customer_id,product_id));
create table private.managers(id uuid primary key references auth.users on delete cascade);
do $$ declare t text; begin foreach t in array array['category','product','customers','orders','order_items','favourites'] loop
execute format('alter table public.%I enable row level security',t);
execute format('revoke all on public.%I from anon,authenticated,public',t); end loop; end $$;
grant select on public.category, public.product to anon,authenticated;
create policy catalogue_read on public.product for select to anon,authenticated using(true);
create policy category_read on public.category for select to anon,authenticated using(true);
grant select,insert,update(display_name) on public.customers to authenticated;
create policy own_profile on public.customers for all to authenticated using(id=(select auth.uid())) with check(id=(select auth.uid()));
grant select on public.orders,public.order_items to authenticated;
create policy own_orders on public.orders for select to authenticated using(customer_id=(select auth.uid()));
create policy own_items on public.order_items for select to authenticated using(exists(select 1 from public.orders o where o.id=order_id));
grant select,insert,delete on public.favourites to authenticated;
create policy own_favourites on public.favourites for all to authenticated using(customer_id=(select auth.uid())) with check(customer_id=(select auth.uid()));
create function private.checkout(token uuid, lines jsonb, address text) returns uuid language plpgsql security definer set search_path='' as $$
declare uid uuid:=auth.uid(); oid uuid; item record; cost numeric; available int;
begin
if uid is null or token is null then raise exception 'Sign in to checkout'; end if;
perform pg_advisory_xact_lock(hashtextextended(uid::text||token::text,0));
select id into oid from public.orders where customer_id=uid and request_id=token;
if found then return oid; end if;
if address is null or length(trim(address)) not between 12 and 400 or jsonb_typeof(lines) is distinct from 'array' then raise exception 'Invalid shipping address or basket'; end if;
if jsonb_array_length(lines) not between 1 and 100 then raise exception 'Invalid basket size'; end if;
insert into public.orders(customer_id,request_id,shipping,total) values(uid,token,trim(address),0) returning id into oid;
for item in select * from jsonb_to_recordset(lines) as x(id int,qty int) order by id loop
select price,stock into cost,available from public.product where id=item.id for update;
if not found or item.qty is null or item.qty not between 1 and 99 or item.qty>available then raise exception 'Quantity unavailable'; end if;
insert into public.order_items values(oid,item.id,item.qty,cost);
update public.product set stock=stock-item.qty where id=item.id;
end loop;
update public.orders set total=(select sum(quantity*unit_price) from public.order_items where order_id=oid) where id=oid;
return oid; end $$;
create function public.checkout(token uuid,lines jsonb,address text) returns uuid language sql security invoker set search_path='' as $$select private.checkout(token,lines,address)$$;
create function private.metrics() returns jsonb language plpgsql security definer set search_path='' as $$
begin
if not exists(select 1 from private.managers where id=auth.uid()) then raise exception 'Management access required' using errcode='42501'; end if;
return jsonb_build_object('products',(select count(*) from public.product),'customers',(select count(*) from public.customers),'orders',(select count(*) from public.orders),'revenue',(select coalesce(sum(total),0) from public.orders),'average',(select coalesce(avg(total),0) from public.orders),
'Best sellers',(select jsonb_object_agg(name,n) from(select p.name,sum(i.quantity) n from public.order_items i join public.product p on p.id=i.product_id group by p.name order by n desc,p.name limit 5)s),
'Revenue by sport',(select jsonb_object_agg(name,n) from(select c.name,coalesce(sum(i.quantity*i.unit_price),0) n from public.category c left join public.product p on p.category_id=c.id left join public.order_items i on i.product_id=p.id group by c.name)s),
'Monthly sales',(select jsonb_object_agg(month_label,n) from(select to_char(created_at at time zone 'Asia/Dubai','YYYY-MM') as month_label,sum(total) n from public.orders group by 1)s),
'Order status',(select jsonb_object_agg(status,n) from(select status,count(*) n from public.orders group by status)s),
'Low stock',(select jsonb_object_agg(name,stock) from public.product where stock<=5)); end $$;
create function public.metrics() returns jsonb language sql security invoker set search_path='' as $$select private.metrics()$$;
revoke all on schema private from public;
grant usage on schema private to authenticated;
revoke all on function private.metrics(),private.checkout(uuid,jsonb,text),public.metrics(),public.checkout(uuid,jsonb,text) from public,anon;
grant execute on function private.metrics(),private.checkout(uuid,jsonb,text),public.metrics(),public.checkout(uuid,jsonb,text) to authenticated;
insert into public.category values(1,'Football'),(2,'Basketball'),(3,'Tennis'),(4,'Fitness equipment'),(5,'Swimming equipment');
insert into public.product values(1,1,'Match Football','Size 5 stitched shell.',129,18,'images/product-1.svg');
insert into public.product values(2,1,'Training Football','Soft-touch size 5.',85,8,'images/product-2.svg');
insert into public.product values(3,1,'Futsal Ball','Low-bounce size 4.',115,4,'images/product-3.svg');
insert into public.product values(4,1,'Junior Football','Lightweight size 3.',65,12,'images/product-4.svg');
insert into public.product values(5,1,'Street Football','Abrasion-resistant cover.',95,0,'images/product-5.svg');
insert into public.product values(6,1,'Goalkeeper Gloves','Padded latex palm.',145,7,'images/product-6.svg');
insert into public.product values(7,2,'Indoor Basketball','Size 7 composite cover.',170,18,'images/product-7.svg');
insert into public.product values(8,2,'Outdoor Basketball','Textured rubber size 7.',95,8,'images/product-8.svg');
insert into public.product values(9,2,'Junior Basketball','Size 5 junior fit.',75,4,'images/product-9.svg');
insert into public.product values(10,2,'Mini Basketball','Size 3 compact design.',45,12,'images/product-10.svg');
insert into public.product values(11,2,'Grip Basketball','Deep channels for control.',125,0,'images/product-11.svg');
insert into public.product values(12,2,'Basketball Hoop','Wall-mounted steel rim.',299,7,'images/product-12.svg');
insert into public.product values(13,3,'Control Tennis Racket','Adult 285 g frame.',259,18,'images/product-13.svg');
insert into public.product values(14,3,'Junior Tennis Racket','Lightweight 23-inch frame.',135,8,'images/product-14.svg');
insert into public.product values(15,3,'Power Tennis Racket','Oversize 105-inch head.',285,4,'images/product-15.svg');
insert into public.product values(16,3,'Tour Tennis Racket','Precision 98-inch head.',420,12,'images/product-16.svg');
insert into public.product values(17,3,'Practice Tennis Balls','Three pressureless balls.',28,0,'images/product-17.svg');
insert into public.product values(18,3,'Match Tennis Balls','Three pressurised balls.',45,7,'images/product-18.svg');
insert into public.product values(19,4,'Hex Dumbbell Pair','Two 8 kg rubber weights.',175,18,'images/product-19.svg');
insert into public.product values(20,4,'Studio Dumbbell Pair','Two 3 kg coated weights.',95,8,'images/product-20.svg');
insert into public.product values(21,4,'Competition Kettlebell','16 kg steel body.',320,4,'images/product-21.svg');
insert into public.product values(22,4,'Training Kettlebell','8 kg cast-iron body.',155,12,'images/product-22.svg');
insert into public.product values(23,4,'Yoga Mat','4 mm textured surface.',80,0,'images/product-23.svg');
insert into public.product values(24,4,'Exercise Mat','8 mm cushioned surface.',119,7,'images/product-24.svg');
insert into public.product values(25,5,'Clear Swim Goggles','Clear indoor lenses.',65,18,'images/product-25.svg');
insert into public.product values(26,5,'Mirror Swim Goggles','Reflective outdoor lenses.',115,8,'images/product-26.svg');
insert into public.product values(27,5,'Junior Swim Goggles','Adjustable junior strap.',49,4,'images/product-27.svg');
insert into public.product values(28,5,'Silicone Swim Cap','Smooth silicone shell.',35,12,'images/product-28.svg');
insert into public.product values(29,5,'Training Swim Cap','Stretch-fit design.',45,0,'images/product-29.svg');
insert into public.product values(30,5,'Open Water Swim Cap','High-visibility orange finish.',55,7,'images/product-30.svg');
commit;
