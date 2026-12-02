"""Модуль для безопасного запуска Godot-игры с зашифрованным .pck файлом.

Скрипт расшифровывает зашифрованный pck "на лету" в memory-mapped файл
(по возможности - на RAM-диске), запускает оригинальный exe, экспортированный
из Godot (собранный с disable_path_overrides=no), передавая ему путь к
расшифрованному pck через --main-pack, а после завершения игры затирает и
удаляет временный файл с диска. Шифрование - AES-256-GCM через PyCryptodome.
"""
import base64
import mmap
import os
import secrets
import subprocess
import sys
import tempfile

from Crypto.Cipher import AES

# Ключ встроен в обфусцированном виде (XOR с постоянной маской). Это НЕ
# настоящая защита - её можно снять реверс-инжинирингом exe, но она не
# позволяет достать ключ простым поиском строк в бинарнике
_OBFUSCATION_MASK: bytes = b'\x37\x91\xa2\x4c\x6f\x18\xd3\xee' * 4  # Маска для XOR, должна совпадать с obfuscate_key.py
_OBFUSCATED_KEY_B64: str = '0rljZUJMQCpidRw1afoNsMfmccJ0uQYNYWqzsdpPzME='  # Заполняется вручную перед сборкой

GODOT_EXE_NAME: str = 'core_engine.exe'  # Имя оригинального exe, экспортированного из Godot
ENCRYPTED_PCK_NAME: str = 'game.data'  # Имя зашифрованного pck рядом со скриптом/exe


def xor_bytes(data: bytes, mask: bytes) -> bytes:
    """Выполняет побайтовый XOR данных с маской (операция симметрична)."""
    return bytes(byte ^ mask[index % len(mask)] for index, byte in enumerate(data))


def get_decryption_key() -> bytes:
    """Восстанавливает ключ шифрования из обфусцированной строки, встроенной в скрипт."""
    obfuscated_key: bytes = base64.urlsafe_b64decode(_OBFUSCATED_KEY_B64)  # Байты обфусцированного ключа
    return xor_bytes(obfuscated_key, _OBFUSCATION_MASK)


def get_ram_backed_temp_dir() -> str:
    """Возвращает путь к RAM-диску, если он доступен, иначе - обычную временную папку ОС."""
    if sys.platform.startswith('linux') and os.path.isdir('/dev/shm'):
        return '/dev/shm'  # На Linux /dev/shm обычно смонтирован как tmpfs (в оперативной памяти)
    return tempfile.gettempdir()  # На Windows/macOS по умолчанию берём системную временную папку


def decrypt_pck_to_mmap(encrypted_path: str, decryption_key: bytes, temp_dir: str) -> str:
    """Расшифровывает pck и записывает результат в файл через memory-mapped доступ."""
    with open(encrypted_path, 'rb') as encrypted_file:
        nonce: bytes = encrypted_file.read(12)  # Первые 12 байт файла - это nonce
        tag: bytes = encrypted_file.read(16)  # Следующие 16 байт - тег аутентификации GCM
        ciphertext: bytes = encrypted_file.read()  # Остальное - собственно шифротекст

    cipher = AES.new(decryption_key, AES.MODE_GCM, nonce=nonce)  # Шифр для расшифровки AES-256-GCM
    plaintext_data: bytes = cipher.decrypt_and_verify(ciphertext, tag)  # Расшифрованные байты pck

    random_suffix: str = secrets.token_hex(8)  # Случайное имя, чтобы не палить структуру проекта
    temp_pck_path: str = os.path.join(temp_dir, f'tmp_{random_suffix}.pck')

    # Заранее выделяем файл нужного размера, чтобы его можно было отобразить через mmap
    with open(temp_pck_path, 'wb') as temp_file:
        temp_file.truncate(len(plaintext_data))

    with open(temp_pck_path, 'r+b') as temp_file:
        with mmap.mmap(temp_file.fileno(), len(plaintext_data)) as memory_map:
            memory_map.write(plaintext_data)  # Запись расшифрованных данных через memory-mapped файл
            memory_map.flush()  # Принудительно сбрасываем данные из mmap на диск/в tmpfs

    return temp_pck_path


def secure_delete(file_path: str) -> None:
    """Затирает файл случайными данными перед удалением, чтобы не оставлять следов на диске."""
    if not os.path.exists(file_path):
        return
    file_size: int = os.path.getsize(file_path)  # Размер файла для затирания
    with open(file_path, 'r+b') as target_file:
        target_file.write(secrets.token_bytes(file_size))  # Перезаписываем случайным мусором
        target_file.flush()
        os.fsync(target_file.fileno())  # Гарантируем запись мусора на физический носитель
    os.remove(file_path)


def run_game(exe_path: str, decrypted_pck_path: str) -> int:
    """Запускает оригинальный Godot exe с переданным расшифрованным pck и ждёт завершения."""
    process = subprocess.Popen([exe_path, '--main-pack', decrypted_pck_path])  # Запуск игры
    return process.wait()  # Дожидаемся закрытия игры, прежде чем удалять временный pck


def main() -> None:
    """Точка входа: расшифровывает pck, запускает игру и затирает временные файлы."""
    base_directory: str = os.path.dirname(os.path.abspath(sys.argv[0]))  # Папка, где лежит launcher
    encrypted_pck_path: str = os.path.join(base_directory, ENCRYPTED_PCK_NAME)
    godot_exe_path: str = os.path.join(base_directory, GODOT_EXE_NAME)

    decryption_key: bytes = get_decryption_key()  # Восстанавливаем ключ из обфусцированной строки
    temp_dir: str = get_ram_backed_temp_dir()  # Папка для временного расшифрованного pck

    decrypted_pck_path: str = decrypt_pck_to_mmap(encrypted_pck_path, decryption_key, temp_dir)
    try:
        run_game(godot_exe_path, decrypted_pck_path)
    finally:
        secure_delete(decrypted_pck_path)  # Удаляем расшифрованный pck в любом случае, даже при ошибке


if __name__ == '__main__':
    main()
