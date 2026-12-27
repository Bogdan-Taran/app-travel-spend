# Серверный контракт аналитики 1.2

Базовые маршруты остаются под /api/v1. Изменения ресурсов используют прежние UUID, Idempotency-Key и version. Денежные значения передаются строками. При смене схемы выполните bootstrap, сохранив локальную очередь.

## Расход

Три значения input_mode: simple (по умолчанию), allocation, items.

- simple: amount и participant_ids. Равные доли.
- allocation: amount и allocations: [{"participant_id":"UUID","amount":"75.00"}]. Нулевые доли допустимы, сумма долей равна amount.
- items: items: [{"id":"UUID","comment":"Tea","note":"","amount":"20.00","participant_ids":["UUID"]}]. amount можно опустить; сервер суммирует позиции. Если передана общая сумма, она должна совпасть с итогом.

Ответ ExpenseOut содержит input_mode, allocations, items, exchange_parts и participant_shares (денежные строки в основной валюте; пустой ключ обозначает нераспределённую сумму). Для pending доли null. Остатки копеек распределяются по наибольшим дробным остаткам и стабильному UUID.

## Обмены

GET/POST /trips/{trip_id}/exchanges, GET/PATCH/DELETE /trips/{trip_id}/exchanges/{exchange_id}. Создание принимает id, exchange_date, from_currency, from_amount, to_currency, to_amount, необязательный base_rate (стоимость единицы отданной валюты в основной), note. Курс вычисляется из фактических сумм. Ответ включает used_amount и remaining_amount. DELETE архивирует. Изменение денежных параметров использованного обмена блокируется.

Расход с rate_mode=exchange и exchange_parts=[{"exchange_id":"UUID","amount":"100"}] использует фиксированный снимок курса выбранного обмена. Частей может быть несколько; их сумма должна совпасть с расходом. Обмены не увеличивают итог сами по себе. Если курс к основной валюте недоступен, расход остаётся pending.

## Отчёты и профиль

GET /trips/{id}/expenses содержит summary всего отфильтрованного периода независимо от пагинации. GET /trips/{id}/analytics возвращает participant_count, rough_per_participant, participant_totals, unassigned_total, умные и грубые расчёты по дням. Фильтры category_ids и participant_ids можно повторять. Для одного дня start=end. Выбор чекбоксов в интерфейсе является локальным состоянием Flutter.

PATCH /me/preferences принимает частичные изменения base_currency, language (ru/en/th/es/zh/de/fr), theme (system/light/dark), icon_theme (стабильный идентификатор набора). GET /timezones?day=YYYY-MM-DD возвращает IANA-идентификаторы и смещения для даты.

## Обложки

GET /covers возвращает каталог стабильных идентификаторов. Файлы готовых обложек должны поставляться с клиентом (для офлайн-режима). Для своей фотографии POST /trips/{id}/cover-assets принимает бинарное тело JPEG/PNG/WebP до 2 МиБ и 1600 px, Idempotency-Key является UUID файла. Затем PATCH поездки с cover_id и актуальной version. GET /trips/{id}/cover-assets/{asset_id} возвращает байты владельцу. Для снятия обложки cover_id=null. Фото нужно сначала загрузить, затем отправить ссылку через синхронизацию.

## Разделение ответственности

Flutter реализует локализацию сообщений по коду ошибки/полю, popup, клавиатуру, навигацию, иконки, выбор фото и чекбоксы. Сервер проверяет данные и возвращает машинные коды 422/409/404, но отрисовка не входит в API.

Синхронизация принимает entity=exchange, поддерживает новые поля expense и trip. При повторном bootstrap старые снимки могут не содержать новые необязательные поля; клиент использует simple и пустые массивы по умолчанию.
