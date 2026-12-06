{ pkgs, ... }:
{
  devShells.bloodhound = pkgs.mkShell {
    buildInputs = with pkgs; [
      bloodhound-ce
      postgresql
      procps
      openssl
      curl
    ];

    shellHook = ''
      export BH_DATA="$PWD/bloodhound_data"
      export PGDATA="$BH_DATA/pgdata"
      export PGHOST="$BH_DATA/pgsock"
      export PGPORT=5432

      mkdir -p "$BH_DATA" "$PGHOST" "$BH_DATA/work"

      if [ ! -f "$PGDATA/PG_VERSION" ]; then
        echo "Initializing PostgreSQL cluster in $PGDATA..."
        initdb -D "$PGDATA" --auth=trust --username=bloodhound --encoding=UTF8 --no-locale >/dev/null
      fi

      echo "Starting PostgreSQL..."
      pg_ctl -D "$PGDATA" -l "$BH_DATA/postgres.log" -o "-k $PGHOST -h 127.0.0.1 -p $PGPORT" start >/dev/null

      until pg_isready -h 127.0.0.1 -p "$PGPORT" -U bloodhound >/dev/null 2>&1; do
        sleep 0.5
      done

      createdb -h 127.0.0.1 -p "$PGPORT" -U bloodhound bloodhound 2>/dev/null || true

      JWT_KEY=$(openssl rand -base64 32)
      cat > "$BH_DATA/bloodhound.config.json" << EOF
      {
        "version": 1,
        "bind_addr": "127.0.0.1:8080",
        "root_url": "http://127.0.0.1:8080",
        "work_dir": "$BH_DATA/work",
        "log_level": "INFO",
        "graph_driver": "pg",
        "database": {
          "connection": "user=bloodhound dbname=bloodhound host=127.0.0.1 port=$PGPORT sslmode=disable"
        },
        "crypto": {
          "jwt": {
            "signing_key": "$JWT_KEY"
          }
        },
        "default_admin": {
          "principal_name": "admin",
          "password": "BloodHound123!",
          "email_address": "admin@localhost",
          "first_name": "Admin",
          "last_name": "User",
          "expire_now": false
        }
      }
      EOF

      cleanup() {
        echo "Shutting down BloodHound CE and PostgreSQL..."
        [ -n "''${BH_PID:-}" ] && kill -SIGTERM "$BH_PID" 2>/dev/null || true
        [ -n "''${BH_PID:-}" ] && wait "$BH_PID" 2>/dev/null || true
        pg_ctl -D "$PGDATA" -m fast stop >/dev/null 2>&1 || true
      }
      trap cleanup EXIT INT TERM

      echo ""
      echo "Starting BloodHound CE..."
      echo "  Web UI:   http://127.0.0.1:8080"
      echo "  Username: admin"
      echo "  Password: BloodHound123! (first run; persisted in $BH_DATA)"
      echo ""

      bloodhound-ce -configfile "$BH_DATA/bloodhound.config.json" &
      BH_PID=$!
      wait "$BH_PID"
    '';
  };
}
