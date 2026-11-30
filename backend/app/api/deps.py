from fastapi import Depends

from app.core.config import Settings, get_settings
from app.core.security import PasswordService, TokenService
from app.db.mongo import MongoDatabase
from app.db.postgres import PostgresDatabase
from app.repositories.operations_repository import OperationsRepository
from app.repositories.product_repository import ProductRepository
from app.repositories.rental_repository import RentalRepository
from app.repositories.user_repository import UserRepository


def get_postgres_db(settings: Settings = Depends(get_settings)) -> PostgresDatabase:
    return PostgresDatabase(settings.database_url)


def get_mongo_db(settings: Settings = Depends(get_settings)) -> MongoDatabase:
    return MongoDatabase(settings.mongo_uri, settings.mongo_db)


def get_user_repo(db: PostgresDatabase = Depends(get_postgres_db)) -> UserRepository:
    return UserRepository(db)


def get_product_repo(
    db: PostgresDatabase = Depends(get_postgres_db),
) -> ProductRepository:
    return ProductRepository(db)


def get_rental_repo(
    db: PostgresDatabase = Depends(get_postgres_db),
) -> RentalRepository:
    return RentalRepository(db)


def get_operations_repo(
    db: PostgresDatabase = Depends(get_postgres_db),
) -> OperationsRepository:
    return OperationsRepository(db)


def get_password_service() -> PasswordService:
    return PasswordService()


def get_token_service(settings: Settings = Depends(get_settings)) -> TokenService:
    return TokenService(settings)
