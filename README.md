# mikrotik-block-ip-by-country

RouterOS-скрипт, який автоматично завантажує IPv4-мережі Росії та Білорусі з [ipdeny.com](https://www.ipdeny.com) і заповнює firewall address list `banned-ip` на MikroTik. Працює безпосередньо на роутері та оновлює список щотижня через вбудований планувальник.

> **Правила фаєрволу не створюються.** Скрипт управляє лише address list. Як його використовувати у firewall-правилах — вирішуєте ви.

---

## Вимоги

- **RouterOS 7.x** — потрібна підтримка `/tool fetch` з `output=user` та `http-header-field`
- Роутер повинен мати доступ до інтернету під час оновлення
- ~500 KB вільного місця на флеш-пам'яті та достатньо RAM для address list (~11 500 записів для RU+BY)

---

## Встановлення

### 1. Завантажте скрипт на роутер

Завантажте `update-banned-ip.rsc` у флеш-пам'ять роутера одним із способів:

- **WinBox**: Files → перетягніть файл
- **FTP/SCP**: `scp update-banned-ip.rsc admin@<router-ip>:/`
- **WebFig**: Files → Upload

### 2. Запустіть скрипт

Підключіться через термінал WinBox або SSH і виконайте:

```routeros
/import update-banned-ip.rsc
```

Скрипт:
1. Завантажить zone-файли RU та BY з ipdeny.com (по 64 KB чанками)
2. Заповнить address list `banned-ip`
3. Створить запис планувальника `update-banned-ip` для щотижневого оновлення о 03:00

---

## Перевірка address list

```routeros
# Загальна кількість записів
/ip firewall address-list print count-only where list=banned-ip

# Кількість за країною
/ip firewall address-list print count-only where list=banned-ip comment=RU
/ip firewall address-list print count-only where list=banned-ip comment=BY

# Перегляд перших записів
/ip firewall address-list print where list=banned-ip
```

Очікувана кількість (оновлюється щодня на ipdeny.com):
- RU: ~11 000–12 000 префіксів
- BY: ~108 префіксів

---

## Перевірка планувальника

```routeros
/system scheduler print where name=update-banned-ip
```

Планувальник спрацьовує щотижня о 03:00 і виконує `/import update-banned-ip.rsc`.

---

## Налаштування

Відредагуйте блок конфігурації на початку `update-banned-ip.rsc` перед імпортом:

| Змінна | За замовчуванням | Опис |
|---|---|---|
| `listName` | `"banned-ip"` | Назва firewall address list |
| `scheduleTime` | `"03:00:00"` | Час щотижневого оновлення |
| `scheduleInterval` | `"7d"` | Інтервал оновлення |
| `skipLines` | `0` | Кількість рядків-заголовків для пропуску (0 для ipdeny.com) |
| `ccLower` | `{"ru";"by"}` | Коди країн у нижньому регістрі (для URL) |
| `ccUpper` | `{"RU";"BY"}` | Коди країн у верхньому регістрі (для коментаря в address list) |

Щоб додати Китай чи будь-яку іншу країну — допишіть до обох масивів на однаковому індексі:

```routeros
:local ccLower {"ru";"by";"cn"}
:local ccUpper {"RU";"BY";"CN"}
```

Після редагування повторно виконайте `/import update-banned-ip.rsc` для застосування змін і оновлення планувальника.

---

## Джерело даних

**ipdeny.com** — безкоштовний сервіс, реєстрація не потрібна. IP-діапазони агрегуються щодня з регіональних інтернет-реєстрів (RIPE NCC, ARIN, APNIC, LACNIC, AFRINIC).

URL zone-файлів:
```
https://www.ipdeny.com/ipblocks/data/countries/ru.zone
https://www.ipdeny.com/ipblocks/data/countries/by.zone
```

Завантаження відбувається чанками по 64 KB через HTTP Range-запити, що дозволяє обробляти файли будь-якого розміру безпосередньо на роутері.

---

## Обробка помилок

- **Помилка завантаження**: наявний address list для цієї країни зберігається без змін, помилка записується в `/log`.
- **Порожній або пошкоджений файл**: те саме — наявні записи зберігаються.
- **Часткова помилка**: якщо завантаження RU не вдалось, але BY — вдалось, список BY оновлюється, а список RU залишається незмінним.

Перегляд логу після запуску:

```routeros
/log print where message~"update-banned-ip"
```

---

## Видалення / Відкат

Видалити записи address list:

```routeros
/ip firewall address-list remove [find list=banned-ip]
```

Видалити планувальник:

```routeros
/system scheduler remove [find name=update-banned-ip]
```

Видалити файл скрипту:

```routeros
/file remove [find name=update-banned-ip.rsc]
```

---

## Подяка

Цей скрипт створено за допомогою [Claude Code](https://claude.ai/code). Дякуємо компанії Anthropic за чудовий інструмент!
