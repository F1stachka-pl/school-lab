$c = Get-Content 'C:\ProgramData\labctl\config.json' -Raw | ConvertFrom-Json
$st = if ($c.student) { [string]$c.student } else { 'student' }
$sid = (Get-LocalUser $st).SID.Value
$hp = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
if (-not $hp) { throw "$st jeszcze nie logował się na tym komputerze" }
$desk = Join-Path $hp 'Desktop'
$box = Join-Path $desk 'Skrzynka redakcji'                 # materiały od Prepare
$task = Join-Path $desk 'ZADANIE - gazetka.txt'
$quiz = Join-Path $desk 'quiz.txt'
$bin = "C:\`$Recycle.Bin\$sid"
$state = 'C:\ProgramData\labctl-lesson\gazetka.json'       # od Prepare: czas i odciski plików (uczeń ich nie zmieni)
$Letter = 'list od wychowawczyni.txt'                       # dokąd, kiedy, ile kosztuje wycieczka
$Cost = 1538                                                # 24 × 37 zł + 650 zł
$Photo = 'IMG_0815.jpg'                                     # choinka, ma się nazywać choinka
$Pictures = @('IMG_0815.jpg', 'zdjęcie klasy.png', 'bałwan.bmp')   # do przeniesienia do Gazetka\Zdjęcia
$Ads = @('reklama - darmowe monety.txt', 'reklama - wygraj telefon.txt')  # do usunięcia
$Decoys = @($Letter, 'kolęda.wav', 'wywiad.rtf')            # tych nie wolno usunąć
$ImageExt = @('.jpg', '.jpeg', '.png', '.bmp', '.gif', '.tif', '.tiff', '.jfif', '.webp')
$Answers = @('B', 'A', 'C', 'B', 'C', 'A')                  # quiz, pytania 1–6
# Odpowiedź słowami zamiast litery („Paint”): słowa każdej odpowiedzi A, B, C.
$Options = @(
  @('kalkulator', 'paint', 'notatnik'),
  @('notatnik', 'paint', 'kalkulator'),
  @('plik', 'folder', 'skrot'),
  @(@('znika', 'tez znika'), @('zostaje'), @('kosza', 'idzie do kosza')),
  @(@('piosenka', 'wav'), @('plan', 'txt'), @('kot', 'jpg', 'obrazek')),
  @(@('uzytkowe', 'programy uzytkowe'), @('systemy', 'operacyjne'), @('foldery')))
# Nazwy, które uczniowie dają (z literówkami, po polsku, po ukraińsku, po angielsku).
$W = @{
  gazetka   = @('gazetka', 'gazeta', 'gazetka klasowa', 'газетка', 'газета', 'newspaper')
  logo      = @('logo', 'logotyp', 'логотип', 'лого', 'logo gazetki')
  ad        = @('ogloszenie', 'ogloszenia', 'ogłoszenie', 'оголошення', 'notice', 'ogl')
  cost      = @('koszt', 'koszty', 'koszta', 'kosz', 'cena', 'wynik', 'вартість', 'ціна', 'кошти', 'cost')
  photos    = @('zdjecia', 'zdjęcia', 'zdjecie', 'foto', 'fotki', 'zdj', 'obrazki', 'obrazy', 'фото', 'фотографії', 'світлини', 'photos', 'pictures')
  tree      = @('choinka', 'choinki', 'chojinka', 'hoinka', 'drzewko', 'drzewo', 'swierk', 'jodla', 'ялинка', 'ялина', 'елка', 'ёлка', 'christmas tree', 'tree', 'xmas tree')
  calc      = @('kalkulator', 'calculator', 'calc', 'kalk', 'калькулятор')
}
