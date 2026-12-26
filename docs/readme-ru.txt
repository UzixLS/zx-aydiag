AYDiag  /  ZX Spectrum 128K  /  boot.B

Q/A   Вверх/вниз       O/P   Изменить
ENTER Выбор или пуск   SPACE Стоп/назад
Убавьте громкость. Перед тестом выберите
устройство в Device и проверьте Ports.

ДЛЯ ВСЕХ УСТРОЙСТВ
Signal generator
  ENTER включает и выключает сигнал.
  Sweep меняет частоту для замера АЧХ
  внешним прибором. Задайте диапазон,
  тип шага, шаг и время на точку.
  ENTER - пуск, пауза, продолжение.
  O/P - на одну точку назад или вперёд.
Register editor
  O/P сразу меняют значение. Для записи
  байта нажмите ENTER и две цифры HEX.
  Q отменяет ввод. WRITE ONLY показывает
  последний отправленный байт.
Music test
  Проверьте, все ли партии звучат
  на своих каналах. O/P меняют трек.
  Любое имя до 8 символов.
  AY .PT3   TurboSound .TS   SAA .ETC
  Beeper и Tape Out .RTT
  ЦАП .MOD или .WAV (1/2/4 канала)
Repeat ON повторяет тест до SPACE.

AY / YM / TurboSound
Для двух PSG выберите Device TURBOSOUND.
Auto test
  Проверяет конфигурацию, биты, адресацию
  и переключение чипов для двух PSG.
Configuration
  По отклику оценивает число PSG,
  семейство AY/YM и независимость чипов.
  R1 - сразу / после смены адреса.
  Hint - гипотеза. FF бывает и на шине
  без ответа. AY8930 probe / RESET ONCE
  сбрасывает регистры при проверке
  банков. Отключите периферию заранее.
Register test
  Пишет шаблоны в R0-RD и сверяет
  значащие биты при чтении.
Address test
  Меняет один регистр и проверяет,
  сохранились ли значения остальных.
TurboSound test
  Проверяет, меняет ли запись в один PSG
  регистры второго.
Sound test
  Тон, шум, огибающая, ступени громкости
  и проход по частотам. Слушайте слева,
  затем справа, затем по центру.
Channel comparison
  Один тон по очереди на одноимённых
  каналах двух PSG. Сравните громкость.
Signal generator
  Выбор PSG, канала, тона, шума, микшера,
  громкости и огибающей.
Register editor
  Сравните Set и Read. Перед изменением
  R7, RE или RF проверьте периферию.
Music test
  Играет PT3 на одном PSG, 02TS на двух.
Data bus test
  Проверяет D0-D7 шаблонами и случайными
  данными. После записи дважды читает
  регистр. Retry XOR отмечает различия.
  0 или 1 - возможно залипание линии.
  Для редких сбоев включите Repeat.

+ Успех   ! Ошибка   - Не проверено
При NO READBACK не доверяйте PASS.

Beeper / Tape Out
Signal generator  Импульсы с регулировкой
  частоты и заполнения.
Sound test        16 тонов, 80-2500 Гц.
Music test        Мелодия RTTTL.
Register editor   Меняет бит выхода.

Covox / SounDrive
Signal generator  Выбор формы и каналов.
  Scan обходит каналы по одному. DC даёт
  постоянный код, BIT WALK - бегущую 1.
Music test        MOD на 8 кГц или WAV.
  В Paso канал 2 вступает со строки 2.
  В Toxic канал 3 вступает через 9 с.
  MOD 1 и 4 слева, 2 и 3 справа.
  В моно слышны все. O/P меняет трек.
  Стерео A слева, B справа. У SounDrive
  A/B слева, C/D справа.
Register editor   Задаёт код каждого ЦАП.

SAA1099
В Device выберите SAM #xxFF или TSFM Pro.
Для ZX-MultiSound оставьте SAM #xxFF.
Тактирование включается автоматически
через #FFFD и отключается при остановке.
Signal generator  Тон и шум на A-F.
  Громкость слева и справа раздельная.
Sound test        Каждый из шести каналов
  звучит сначала слева, затем справа.
Music test        E-Tracker на 6 каналов.
  Шкалы слева и справа - уровни 0-F.
  T - тон, N - шум.
Register editor   Запись в 21 регистр.

MIDI OUT
Device  128 std, TS chip 1 или 2, ShamaZX.
Sound test   Гамма, сила удара, панорама
  и плавное изменение высоты ноты.
Channel test По 4 ноты на канал.
  На канале 10 должны звучать ударные.
Music test   Сначала шлёт System Reset.
  .MID тип 0, PPQN, до 32 КБ.
  O/P меняют трек. Шкалы - Velocity.
Manual control
  ENTER шлёт Program, CC value или bend.
  На Note и Velocity включает и глушит
  ноту. Panic глушит все 16 каналов.
Piano   A S D F G H J K - белые клавиши.
  W E T Y U - чёрные. O/P меняют октаву.
  ENTER - Panic. SPACE - стоп и выход.

Turbo Sound FM
Auto test   Таймеры, BUSY, выбор чипа.
Sound test  Шесть каналов, операторы
  и алгоритмы двух YM2203.
Signal generator  Тембр, частота, Sweep.
Register editor   O/P в строке Bank
  меняет группу регистров и чип.
Music test  .VGY, только FM.
  NO READBACK - нет надёжного ответа.
  При проблемах попробуйте 3.5 МГц.

General Sound
Auto test       Связь через BB и B3.
Configuration   Версия ROM и память.
Sound test      Сэмпл на каналах A-D.
Music test      Аппаратный .MOD.
  Звуковые тесты сбрасывают память GS!
Data bus test   ENTER загрузит код в GS
  и сотрёт данные платы. SPACE отменяет.
  Repeat ON - до SPACE. Счётчики ошибок
  и обменов в HEX. При RESET GS REQUIRED
  перезапустите плату.

SID
Device  #xxCF или порты AY с выбором FC.
Auto test  OSC3 и ENV3 при чтении.
Sound test  Три голоса, формы, фильтры.
Signal generator  ADSR, ширина, Sweep.
Register editor  O/P на Bank - группа.
Music test  .SIR для одного SID.

OPL3
Auto test   Проверка таймеров YMF262.
Sound test  18 каналов, 6 пар, стерео,
  формы волн и ударные.
Signal generator  2-op, 4-op и Sweep.
Register editor  O/P на Bank - группа.
Music test  .VG3, оба банка.
  Потоки .VGY, .SIR и .VG3 до 32 КБ
  создаёт add_music.py на ПК.
