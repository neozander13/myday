set -eu
id myday >/dev/null 2>&1 || useradd -r -s /usr/sbin/nologin myday
install -d -m750 -g myday /etc/myday
install -d -m700 -o myday /var/lib/myday
install -d /opt/myday
install -m644 api.py /opt/myday
install -m640 -g myday keys /etc/myday/keys
if [ ! -e /etc/myday/tls.key ]; then
 openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 1095 -subj '/CN=MyDay' -addext "subjectAltName=IP:194.32.230.12" -keyout /etc/myday/tls.key -out /etc/myday/tls.crt
fi
install -m644 myday.service /etc/systemd/system/
install -m644 nginx.conf /etc/nginx/conf.d/myday.conf
if [ "$(readlink /etc/nginx/sites-enabled/default || true)" = /etc/nginx/sites-available/default ]; then
 mv /etc/nginx/sites-enabled/default /root/myday-original-nginx-default
fi
nginx -t
systemctl daemon-reload
systemctl enable myday
systemctl restart myday
systemctl reload nginx
install -m700 backup.sh /opt/myday/
install -m644 myday-backup.* /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now myday-backup.timer
