"""Модуль для шифрования экспортированного Godot .pck файла.

Скрипт читает исходный .pck, шифрует его алгоритмом AES-256-GCM (через
библиотеку PyCryptodome) и сохраняет результат под произвольным расширением
(по умолчанию .data), чтобы скрыть сам факт того, что это зашифрованный pck.
"""
import argparse
import base64
import os
import secrets

from Crypto.Cipher import AES


def generate_key() -> bytes:
    """Генерирует случайный 256-битный ключ шифрования."""
    return secrets.token_bytes(32)  # 32 байта = 256 бит, подходит для AES-256


def load_or_create_key(key_path: str) -> bytes:
    """Загружает ключ из файла либо создаёт новый, если файла ещё нет."""
    if os.path.exists(key_path):
        with open(key_path, 'rb') as key_file:
            encoded_key: bytes = key_file.read()  # Содержимое файла ключа (base64)
        return base64.urlsafe_b64decode(encoded_key)

    new_key: bytes = generate_key()  # Генерируем новый ключ, если файла нет
    with open(key_path, 'wb') as key_file:
        key_file.write(base64.urlsafe_b64encode(new_key))  # Сохраняем ключ в base64
    return new_key


def encrypt_pck(source_path: str, destination_path: str, encryption_key: bytes) -> None:
    """Шифрует файл .pck целиком и сохраняет результат под новым именем/расширением."""
    with open(source_path, 'rb') as source_file:
        plaintext_data: bytes = source_file.read()  # Исходные байты pck

    nonce: bytes = secrets.token_bytes(12)  # Одноразовый вектор инициализации для GCM
    cipher = AES.new(encryption_key, AES.MODE_GCM, nonce=nonce)  # Шифр AES-256-GCM
    ciphertext: bytes
    tag: bytes
    ciphertext, tag = cipher.encrypt_and_digest(plaintext_data)  # Шифротекст и тег аутентификации отдельно

    with open(destination_path, 'wb') as destination_file:
        destination_file.write(nonce)  # 12 байт nonce
        destination_file.write(tag)  # 16 байт тега аутентификации
        destination_file.write(ciphertext)  # Затем сам шифротекст


def main() -> None:
    """Точка входа: разбирает аргументы командной строки и запускает шифрование."""
    parser = argparse.ArgumentParser(description='Шифрование экспортированного .pck файла Godot')
    parser.add_argument('input_pck', help='Путь к исходному .pck файлу')
    parser.add_argument('-o', '--output', default=None, help='Путь к выходному зашифрованному файлу')
    parser.add_argument('-k', '--key-file', default='pck.key', help='Файл с ключом шифрования')
    arguments = parser.parse_args()

    # Если выходной путь не задан - меняем расширение на .data, чтобы замаскировать файл
    output_path: str = arguments.output or (os.path.splitext(arguments.input_pck)[0] + '.data')
    encryption_key: bytes = load_or_create_key(arguments.key_file)  # Получаем или создаём ключ

    encrypt_pck(arguments.input_pck, output_path, encryption_key)
    print(f'Готово: {arguments.input_pck} -> {output_path}')
    print(f'Ключ сохранён в {arguments.key_file}. Его нужно обфусцировать и встроить в launcher.py.')


if __name__ == '__main__':
    main()
