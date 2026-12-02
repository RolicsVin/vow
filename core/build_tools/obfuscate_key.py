"""Вспомогательный модуль для обфускации ключа шифрования перед вставкой в launcher.py.

Ключ сам по себе не становится безопаснее от XOR-маски - любой, кто
декомпилирует exe, сможет её снять. Единственная цель - чтобы ключ не
лежал в коде открытым текстом и не находился простым поиском строк
(strings.exe / grep) по бинарнику.
"""
import base64
import sys

# Эта же маска должна быть прописана в launcher.py - значения обязаны совпадать
_OBFUSCATION_MASK: bytes = b'\x37\x91\xa2\x4c\x6f\x18\xd3\xee' * 4  # 32 байта для XOR


def xor_bytes(data: bytes, mask: bytes) -> bytes:
    """Выполняет побайтовый XOR данных с маской (операция симметрична)."""
    return bytes(byte ^ mask[index % len(mask)] for index, byte in enumerate(data))


def main() -> None:
    """Читает ключ из файла pck.key и выводит обфусцированную строку для вставки в launcher.py."""
    key_file_path: str = sys.argv[1] if len(sys.argv) > 1 else 'pck.key'  # Путь к файлу ключа
    with open(key_file_path, 'rb') as key_file:
        raw_key: bytes = base64.urlsafe_b64decode(key_file.read())  # Исходный 32-байтный ключ

    obfuscated_key: bytes = xor_bytes(raw_key, _OBFUSCATION_MASK)  # Применяем XOR-маску
    obfuscated_key_b64: str = base64.urlsafe_b64encode(obfuscated_key).decode('ascii')

    print('Вставьте эту строку в launcher.py вместо _OBFUSCATED_KEY_B64:')
    print(obfuscated_key_b64)


if __name__ == '__main__':
    main()
