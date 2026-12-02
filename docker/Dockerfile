FROM jesus_fajardo:1.1
RUN sed -i 's/80/8080/g' /etc/apache2/sites-available/000-default.conf /etc/apache2/ports.conf &&     chown -R www-data:www-data /var/www/html /var/log/apache2 /var/run/apache2
USER www-data
EXPOSE 8080
