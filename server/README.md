# Сервер STRAIN: лента тренировок

Профили, подписки, посты с фото и тренировкой, лайки, комментарии, чаты и общий ИИ-прокси. Код —
`server.js` (маршруты `/health`, `/v2`), `social.js`, `ai.js`, `post-moderation.js` и `profile-showcase.js`.

Данные ленты хранятся в Postgres. Диск бесплатного Render стирается при каждом
засыпании сервера, поэтому база нужна отдельная — бесплатный **Neon** подходит.

## Настройка за 10 минут

### 1. База Neon (бесплатно)

1. Открой https://neon.tech → **Sign up** → войди через GitHub.
2. **Create project**: имя `strain`, регион **AWS Europe Central (Frankfurt)**.
3. На странице проекта нажми **Connect** и скопируй строку подключения —
   она начинается с `postgresql://` и заканчивается на `?sslmode=require`.
   Это пароль от базы: никому не пересылай и не клади в репозиторий.

### 2. Render

1. Открой https://dashboard.render.com → свой сервис STRAIN.
2. **Environment** → **Add Environment Variable**:
   - Key: `DATABASE_URL`
   - Value: строка из Neon
3. **Settings → Build & Deploy** проверь:
   - Root Directory: `server`
   - Build Command: `npm install`
   - Start Command: `npm start`
   - Branch: ветка, где лежит этот код (`main` после слияния).
4. **Manual Deploy → Deploy latest commit**.

### 3. Проверка

Открой `https://<твой-сервер>.onrender.com/health` — в ответе должно быть
`"social": true`. Таблицы база создаёт сама при первом запуске.

## Бесплатные лимиты

- Neon: 0,5 ГБ. Фото сжимаются на телефоне до ~200 КБ — это тысячи постов.
- Render: сервер засыпает через 15 минут без запросов. Workflow
  `.github/workflows/keepalive.yml` пингует его раз в 10 минут (работает из `main`).

## Проверка кода

```
cd server && npm install
TEST_DATABASE_URL=postgres://user:pass@localhost:5432/strain_test npm test
```

В GitHub Actions то же самое делает `.github/workflows/server.yml` на временном Postgres.

## Удаление постов администратором

Право `canModeratePosts` приходит только в собственном профиле `/v2/me`.
Сервер проверяет активную запись `post_moderator_grants` при каждом удалении;
отправить флаг прав через PATCH профиля нельзя. Автор по-прежнему может удалять свои посты.
Удаление чужой публикации сохраняет ID администратора, автора и поста в `post_moderation_log`.

Одобренные выдачи записаны в `server/moderation-grants.json`. Workflow **Publish post moderation**
использует существующий `RENDER_API_KEY`, читает фактическую базу сервиса `strain-feed`,
однократно находит подтверждённый аккаунт и сохраняет его постоянный ID. Строка подключения
не печатается в логах. Повторный запуск использует сохранённый ID даже после смены ника;
удаление аккаунта и повторная регистрация старого ника не передают права новому владельцу.
Чтобы отозвать право, владелец базы устанавливает `revoked_at = now()` у активных записей аккаунта.
Клиентам iOS и Android требуется версия с поддержкой меню модерации.

## Витрина профиля

API 8 добавляет `avatarMotion`, `coverMotion`, `featuredBadges` (до трёх полученных наград)
и `profileAccent`. `avatar` / `cover` остаются статичными JPEG-постерами для совместимости.
`POST /v2/profile-media` принимает GIF до 10 секунд / 120 кадров и MP4 до 6 секунд,
максимум 8 МБ. `GET /v2/profile-media/:id` поддерживает HTTP Range для системных плееров.
Установить анимацию может только загрузивший её аккаунт. Смена статичного фото старым
клиентом сбрасывает предыдущую анимацию. Неиспользуемые старые анимации удаляются.
Workflow **Publish backend** публикует код в существующий Render-сервис и проверяет API 10 (`/v2/ai/*`);
новая база и новые секреты для базовой ленты не требуются (для общего ИИ см. `docs/shared-ai-setup.md`).

### Profile badge placement (API 9)

`PATCH /v2/me` accepts `badgePositions: {achievementId: {x, y}}` for the currently featured badges (or `featuredBadges` in the same patch). Coordinates are relative to avatar diameter, independent of screen size. Up to three finite positions are accepted; x is in [-1.4, 1.4], y in [-0.85, 0.26]. Other users receive the saved placement via the profile response. Legacy clients preserve these fields.

## Безопасная запись облачных копий

`GET /v2/me/backup?meta=1` возвращает `conditionalWrites: true` и `revision`
(`null`, если копии нет). Та же версия входит в ответ скачивания копии.
Для создания клиент отправляет `If-None-Match: *`, для замены —
`If-Match: "<revision>"`. Условие проверяется атомарно в PostgreSQL:
при конфликте сервер отвечает `412`, без условия — `428`. Старая копия
при этом сохраняется. Каждая успешная запись возвращает новую версию.

Клиент запоминает версию только после успешной записи или восстановления
локальных данных из этой копии. Чтение метаданных не разрешает автозамену.
Вход в другой аккаунт и импорт файла сбрасывают запомненную версию.
При ручной замене незнакомой копии приложение спрашивает подтверждение;
автоматическая замена в этом случае блокируется.

Сначала обновите сервер, затем приложения. Новый клиент блокирует запись,
если сервер ещё не поддерживает условные операции. Старые клиенты после
обновления сервера могут скачивать копии, но для записи требуется обновление.
