from pymongo import MongoClient
from pymongo.database import Database


class MongoDatabase:
    """Cliente PyMongo para almacenamiento analítico OLAP."""

    def __init__(self, uri: str, db_name: str) -> None:
        self._uri = uri
        self._db_name = db_name

    def get_database(self) -> Database:
        client = MongoClient(self._uri, serverSelectionTimeoutMS=5000)
        return client[self._db_name]
