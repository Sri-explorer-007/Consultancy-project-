"""Generate a bcrypt password hash for seeding the initial Admin user."""

import getpass
# pyrefly: ignore[missing-import]
import bcrypt


def main() -> None:
    password = getpass.getpass("Admin password: ").encode("utf-8")
    hashed = bcrypt.hashpw(password, bcrypt.gensalt(rounds=12)).decode("utf-8")
    print(hashed)


if __name__ == "__main__":
    main()
